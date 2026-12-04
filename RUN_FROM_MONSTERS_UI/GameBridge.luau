--!strict
--[[
	RUN FROM MONSTERS UI v2 — GameBridge.luau

	THE SINGLE FILE YOU EDIT TO WIRE THIS UI TO YOUR EXISTING GAME.
	Supports 4 zero-friction wiring modes (mix and match freely!):
	  1. CONFIG.Remotes     — Map your existing RemoteEvent/RemoteFunction names + snapshot field adapter.
	  2. CONFIG.Attributes  — Auto-reads ReplicatedStorage / LocalPlayer Attributes + Humanoid HP + leaderstats.
	  3. GameBridge.API     — Push state directly from your existing client scripts (`PushState`, `EmitFeedback`, `SetAbilitiesFromConfig`).
	  4. Auto-Preview Mode  — Safely activates ONLY when no live remotes or game attributes are present.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Core = script.Parent:WaitForChild("Core")
local UIStore = require(Core:WaitForChild("UIStore"))
local Trove = require(Core:WaitForChild("Trove"))

local GameBridge = {}

-- Clone a store list plus each entry table, so preview writes below never
-- mutate live store state in place (same-table Set() calls are silently
-- dropped by UIStore's DeepEqual check, starving all subscribers).
local function cloneList(list: { any }): { any }
	local out = table.create(#list)
	for i, entry in ipairs(list) do
		if type(entry) == "table" then
			out[i] = table.clone(entry)
		else
			out[i] = entry
		end
	end
	return out
end

-- Emit a feel event when an action result reports success, uniformly across
-- injected handlers, live remotes and preview simulation.
local function emitIfSuccess(eventName: string, payload: { [string]: any }, res: any): any
	if type(res) == "table" and res.Success then
		UIStore.EmitEvent(eventName, payload)
	end
	return res
end

--// =========================================================================
--// 1. WIRING CONFIGURATION — EDIT ONLY THIS TABLE TO MATCH YOUR GAME!
--// =========================================================================
GameBridge.CONFIG = {
	-- Set true to force offline preview toolbar even when remotes exist.
	ForcePreview = false,

	-- Map logical UI remote slots to the EXACT names in your ReplicatedStorage.
	-- Leave any unused remote as nil; the UI degrades gracefully!
	Remotes = {
		StateSync            = "StateSync",            -- RemoteEvent (Server -> Client snapshot table)
		RoundFeedback        = "RoundFeedback",        -- RemoteEvent (Server -> Client: eventName, payload)
		PunchRemote          = "PunchRemote",          -- RemoteEvent (Client -> Server: charge, released)
		GodzillaCommandEvent = "GodzillaCommandEvent", -- RemoteEvent (Client -> Server: abilityId)
		RunnerAction         = "RunnerAction",         -- RemoteEvent (Client -> Server: actionId)
		ReturnToLobby        = "ReturnToLobby",        -- RemoteEvent (Client -> Server)
		PurchaseItem         = "PurchaseItem",         -- RemoteFunction (itemId) -> {Success, Message?}
		EquipItem            = "EquipItem",            -- RemoteFunction (itemId, category) -> {Success, Message?}
		ClaimQuest           = "ClaimQuest",           -- RemoteFunction (questId) -> {Success, Message?}
	},

	-- Optional: auto-bind attributes from ReplicatedStorage or LocalPlayer if your game uses Attributes!
	-- Format: [StoreKey] = { Source = "ReplicatedStorage" | "LocalPlayer", Attribute = "AttrName" }
	AttributeBindings = {
		RoundPhase         = { Source = "ReplicatedStorage", Attribute = "RoundPhase" },
		RoundTimeRemaining = { Source = "ReplicatedStorage", Attribute = "RoundTimeRemaining" },
		CityDestruction    = { Source = "ReplicatedStorage", Attribute = "CityDestruction" },
		AliveRunnerCount   = { Source = "ReplicatedStorage", Attribute = "AliveRunnerCount" },
		PlayerRole         = { Source = "LocalPlayer",       Attribute = "PlayerRole" },
		MovementState      = { Source = "LocalPlayer",       Attribute = "MovementState" },
		FlowMomentum       = { Source = "LocalPlayer",       Attribute = "FlowMomentum" },
		BeamMode           = { Source = "LocalPlayer",       Attribute = "BeamMode" },
	},

	-- Optional: rename incoming server snapshot keys to UIStore keys here!
	-- Example: if your server sends `{ phase = "ACTIVE", destruction = 22.5 }`, map them here.
	SnapshotFieldMap = {
		phase         = "RoundPhase",
		role          = "PlayerRole",
		timeLeft      = "RoundTimeRemaining",
		destruction   = "CityDestruction",
		coins         = "RunnerCoins",
		alive         = "AliveRunnerCount",
		beamMode      = "BeamMode",
		rampage       = "MonsterRampage",
	} :: { [string]: string },

	-- Optional: automatically read Humanoid.Health / MaxHealth and leaderstats.Coins / Wins
	-- Live InvokeServer budget: requests resolving after this many seconds still
	-- apply their result, but RequestTimedOut fires IN ADDITION, so the UI can
	-- escalate retroactively (double-toast) instead of resolving late/silent.
	PurchaseTimeout = 10,

	AutoBindHumanoid = true,
	AutoBindLeaderstats = true,
	LeaderstatsCoinsName = "Coins",
	LeaderstatsWinsName = "Wins",
}

GameBridge.IsPreview = false
local _trove = Trove.New()
-- Respawn-scoped child troves: each new character / leaderstats folder
-- Cleans the previous generation's binds instead of accumulating dead
-- connections in the root trove for the rest of the session.
local _charTrove = Trove.New()
local _statsTrove = Trove.New()
_trove:Add(_charTrove)
_trove:Add(_statsTrove)
local _remotes: { [string]: Instance } = {}
local _actionHandlers: { [string]: (...any) -> any } = {}
local _mockCooldowns: { [string]: number } = {}

-- Bridge generation: bumped on every Ready/Destroy so stale re-discovery and
-- timed-out request threads can never mutate the new generation's state.
local _generation = 0
-- Late-remote waiter tokens: one WaitForChild thread per name; a refresh that
-- clears this table orphans older threads (they abort on wake instead of
-- applying), so repeated manual refreshes can never stack waiters.
local _remoteWaiters: { [string]: number } = {}
local _waiterSeq = 0
-- Event remotes already wired to the trove (re-sweeps skip same instances).
local _wiredEvents: { [string]: Instance } = {}
-- Number of live InvokeServer calls currently in flight (diagnostics).
local _inflight = 0
-- Idempotency-keyed ledger: latest entry per live transaction category.
local _ledger: { [string]: any } = {}

--// =========================================================================
--// 2. DIRECT LUA API (call from your existing Parkour/Godzilla/Round scripts)
--// =========================================================================
local SNAPSHOT_SCHEMA: { [string]: string } = {
	PlayerRole = "string",
	RoundPhase = "string",
	RoundTimeRemaining = "number",
	RoundTimeTotal = "number",
	CityDestruction = "number",
	CityDestructionMax = "number",
	RunnerCoins = "number",
	RunnerCoinsMax = "number",
	AliveRunnerCount = "number",
	PlayerHealth = "number",
	PlayerHealthMax = "number",
	PlayerStamina = "number",
	PlayerStaminaMax = "number",
	MovementState = "string",
	MovementSpeed = "number",
	FlowMomentum = "number",
	DashCooldown = "number",
	PunchCharge = "number",
	PunchState = "string",
	MonsterName = "string",
	MonsterAbilities = "table",
	BeamMode = "string",
	BeamState = "string",
	BeamHeat = "number",
	BeamFuel = "number",
	MonsterRampage = "number",
	RadarPositions = "table",
	MonsterChance = "number",
	CurrencyBalance = "number",
	Wins = "number",
	PremiumBalance = "number",
	MonsterProximity = "number",
	MonsterDistance = "number",
	SpectatorTarget = "string",
	SpectatorMode = "string",
	SpectatorTelemetry = "table",
	RoundWinner = "string",
	RoundResults = "table",
	ShopCatalog = "table",
	LockerItems = "table",
	Quests = "table",
	Leaderboard = "table",
	Settings = "table",
	InputBindings = "table",
}

local SNAPSHOT_MIN_INTERVAL = 1 / 20
local _lastPushAt = 0
local _queuedPatch: { [string]: any }? = nil
local _flushScheduled = false

--// ---- Transaction ledger + remote re-discovery (fix-pack step 3) ----------
-- Idempotency-keyed ledger design (why RequestTimedOut is ADDITIVE, not
-- exclusive): a live InvokeServer cannot be cancelled once yielded, and Roblox
-- gives no client-side timeout for RemoteFunctions. So a "timed out" purchase
-- may still succeed server-side seconds later; discarding its result would
-- double-charge the user if they retry. The ledger therefore resolves every
-- invocation in-place (Success/Failed + ElapsedMs) exactly once, and the
-- timeout is a *UI escalation* fired alongside: no derivation, no congrats
-- until the server confirms. ShopView renders from the ledger, not from the
-- return value, so nothing is ever double-applied.
local _clockNow = (os and (os :: any).clock) or tick

local function takeSnapshot(): { [string]: any }
	local snap: { [string]: any } = {}
	for k, v in pairs(_ledger) do
		if type(v) == "table" then
			local copy: { [string]: any } = {}
			for ck, cv in pairs(v) do copy[ck] = cv end
			snap[k] = copy
		else
			snap[k] = v
		end
	end
	return snap
end

local function discoveryRoot(): Instance
	local rs = game:GetService("ReplicatedStorage")
	local localPlayer: Player? = Players.LocalPlayer
	local root: Instance = rs
	if localPlayer then
		local pg = localPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then root = pg end
	end
	return root
end

local function onStateSync(snapshot: any)
	if type(snapshot) == "table" then
		GameBridge.PushState(snapshot)
	end
end

local function onRoundFeedback(eventName: any, payload: any)
	if type(eventName) == "string" then
		UIStore.EmitEvent(eventName, payload)
	end
end

-- Wire StateSync/RoundFeedback exactly once per instance. Shared by the Init
-- sweep and late arrivals, so a re-sweep can neither double-connect nor drop.
local function wireEventRemote(name: string, inst: Instance)
	if name ~= "StateSync" and name ~= "RoundFeedback" then return end
	if not inst:IsA("RemoteEvent") then return end
	if _wiredEvents[name] == inst then return end
	_wiredEvents[name] = inst
	if name == "StateSync" then
		_trove:Connect((inst :: RemoteEvent).OnClientEvent, onStateSync)
	else
		_trove:Connect((inst :: RemoteEvent).OnClientEvent, onRoundFeedback)
	end
end

-- Refresh a single remote slot. If `wait` is true the caller opted into
-- yielding until the remote arrives (manual refresh); generation-guarded so a
-- stale thread can never resurrect an old lookup into the new generation.
-- Late arrivals wire their inbound handlers here and flip a preview-mode
-- bridge live the moment StateSync/RoundFeedback shows up (unless
-- ForcePreview pins preview on).
local function refreshRemote(name: string, gen: number, wait: boolean): Instance?
	if gen ~= _generation then return nil end
	local want = GameBridge.CONFIG.Remotes[name]
	if want == nil then
		_remotes[name] = nil
		return nil
	end
	local root = discoveryRoot()
	local found: Instance? = root:FindFirstChild(want :: string, true)
	if found == nil and wait then
		found = root:WaitForChild(want :: string, 60)
	end
	if gen ~= _generation then return nil end
	_remotes[name] = found
	if found ~= nil then
		wireEventRemote(name, found)
		if (name == "StateSync" or name == "RoundFeedback")
			and (found :: Instance):IsA("RemoteEvent")
			and not GameBridge.CONFIG.ForcePreview
		then
			GameBridge.IsPreview = false
		end
	end
	return found
end

-- One 60 s WaitForChild waiter per missing slot, guarded by token: any
-- refresh in between invalidates the token, so the thread aborts on wake.
local function spawnWaiter(name: string, gen: number)
	if _remoteWaiters[name] ~= nil then return end
	_waiterSeq += 1
	local token = _waiterSeq
	_remoteWaiters[name] = token
	task.spawn(function()
		refreshRemote(name, gen, true)
		if gen ~= _generation then return end
		if _remoteWaiters[name] ~= token then return end
		_remoteWaiters[name] = nil
	end)
end

-- Re-run discovery. `name` narrows to one slot (default: all). With
-- `wait=true` missing slots get a 60 s WaitForChild waiter instead of a bare
-- sweep. Never throws; wait=false never yields, so a heartbeat caller can run
-- it on disconnect frames without hitching. Clearing the waiter table first
-- orphans older waiters (token mismatch on wake) instead of stacking them.
function GameBridge.RefreshRemotes(name: string?, wait: boolean?)
	local gen = _generation
	table.clear(_remoteWaiters)
	if name ~= nil then
		if wait then
			spawnWaiter(name, gen)
		else
			refreshRemote(name, gen, false)
		end
		return
	end
	if wait then
		for slotName, _ in pairs(GameBridge.CONFIG.Remotes) do
			if gen ~= _generation then return end
			if _remotes[slotName] == nil then
				spawnWaiter(slotName, gen)
			end
		end
		return
	end
	for slotName, _ in pairs(GameBridge.CONFIG.Remotes) do
		if gen ~= _generation then return end
		refreshRemote(slotName, gen, false)
	end
end

-- Tracked live invocation. Calls `invoker` (the pcall'd InvokeServer) on a
-- fresh thread and returns immediately. Emits RequestLive(kind, payload)
-- BEFORE the first yield so the purchase/equip/claim UI can flip to pending
-- state synchronously; resolves exactly one of RequestResolved / (Request
-- timed out live, then RequestResolved late) so views keyed on the category
-- idempotency key can never double-apply. All yields honor the generation
-- captured at call time; a Destroy/Ready re-init simply orphans threads of
-- the previous generation (they update only the dead ledger table).
local function invokeTracked(kind: string, invoker: () -> (boolean, any), payload: { [string]: any })
	_inflight += 1
	local gen = _generation
	local entry: { [string]: any } = {
		Key = kind, Status = "PENDING", Payload = payload,
		StartedAt = _clockNow(), ElapsedMs = 0,
		Success = false, Message = "Working...",
	}
	_ledger[kind] = entry
	UIStore.Patch({ PendingRequests = takeSnapshot() })
	UIStore.EmitEvent("RequestLive", { Key = kind, Payload = payload })
	task.spawn(function()
		local ok, res = invoker()
		if gen ~= _generation then return end
		local elapsedMs = math.floor((_clockNow() - (entry.StartedAt :: number)) * 1000 + 0.5)
		if type(res) == "table" then
			entry.Success = res.Success == true
			entry.Message = res.Message or (if entry.Success then "Done." else "Request failed.")
		else
			entry.Success = false
			entry.Message = "Service unavailable."
		end
		-- Mark resolved BEFORE the timeout thread's next heartbeat check can
		-- run: both this assignment and the check below run on the same thread
		-- (this one), so the handoff is atomic by construction.
		entry.Status = "RESOLVED"
		entry.ElapsedMs = elapsedMs
		_inflight -= 1
		-- The entry mutated in place above; only re-mirror when no newer
		-- same-key invocation superseded it meanwhile (double-click race).
		if _ledger[kind] == entry then
			UIStore.Patch({ PendingRequests = takeSnapshot() })
		end
		UIStore.EmitEvent("RequestResolved", { Key = kind, Success = entry.Success, Message = entry.Message, ElapsedMs = elapsedMs, Payload = payload })
	end)
	task.delay(GameBridge.CONFIG.PurchaseTimeout, function()
		if gen ~= _generation then return end
		local current = _ledger[kind]
		if current ~= entry or current.Status ~= "PENDING" then return end
		current.ElapsedMs = math.floor((_clockNow() - (current.StartedAt :: number)) * 1000 + 0.5)
		UIStore.Patch({ PendingRequests = takeSnapshot() })
		UIStore.EmitEvent("RequestTimedOut", { Key = kind, ElapsedMs = current.ElapsedMs, Payload = payload })
	end)
end

-- Diagnostics snapshot for the preview toolbar / smokes: NOT the store copy.
function GameBridge.GetStatus(): { [string]: any }
	local remotes: { [string]: boolean } = {}
	for name, want in pairs(GameBridge.CONFIG.Remotes) do
		remotes[name] = _remotes[name] ~= nil and want ~= nil
	end
	return {
		IsPreview = GameBridge.IsPreview,
		Inflight = _inflight,
		Generation = _generation,
		Remotes = remotes,
		Pending = takeSnapshot(),
	}
end

local function validateAndNormalize(patch: { [string]: any }): { [string]: any }
	local normalized: { [string]: any } = {}
	for k, v in pairs(patch) do
		local mapped = GameBridge.CONFIG.SnapshotFieldMap[k] or k
		local expected = SNAPSHOT_SCHEMA[mapped]
		if expected ~= nil and type(v) == expected then
			if type(v) == "number" and v ~= v then
				continue
			end
			normalized[mapped] = v
		end
	end
	return normalized
end

function GameBridge.PushState(patch: { [string]: any }, immediate: boolean?)
	if type(patch) ~= "table" then return end
	local normalized = validateAndNormalize(patch)
	if next(normalized) == nil then return end

	local now = os.clock()
	if immediate or (now - _lastPushAt) >= SNAPSHOT_MIN_INTERVAL then
		_lastPushAt = now
		UIStore.DiffPatch(normalized)
		return
	end

	if not _queuedPatch then
		_queuedPatch = normalized
	else
		for k, v in pairs(normalized) do
			(_queuedPatch :: any)[k] = v
		end
	end
	if not _flushScheduled then
		_flushScheduled = true
		task.delay(SNAPSHOT_MIN_INTERVAL, function()
			_flushScheduled = false
			local pending = _queuedPatch
			_queuedPatch = nil
			if pending then
				_lastPushAt = os.clock()
				UIStore.DiffPatch(pending)
			end
		end)
	end
end

function GameBridge.EmitFeedback(eventName: string, payload: any)
	UIStore.EmitEvent(eventName, payload)
end

-- Override any UI button/keybind action locally (e.g. hook directly into your existing client controller!)
function GameBridge.SetActionHandler(actionName: string, handler: (...any) -> any)
	_actionHandlers[actionName] = handler
end

-- Directly feed your `GameConfig.Kaijus[id]` table to populate the dynamic KaijuAbilityBar!
function GameBridge.SetAbilitiesFromConfig(kaijuName: string, abilities: { any })
	local formatted = {}
	for _, ab in ipairs(abilities) do
		table.insert(formatted, {
			Id = ab.Id or ab.Name or "ABILITY",
			Name = ab.Name or ab.Id or "ABILITY",
			Key = ab.Key or ab.Keybind or "",
			Icon = ab.Icon or "Monster",
			Accent = ab.Accent,
			Cooldown = 0,
			CooldownMax = ab.Cooldown or ab.CooldownMax or 3,
			Ready = true,
		})
	end
	UIStore.Patch({
		MonsterName = kaijuName,
		MonsterAbilities = formatted,
	})
end

--// =========================================================================
--// 3. INTERNAL DISCOVERY & AUTO-BINDING
--// =========================================================================
local function bindHumanoid(player: Player)
	local function onChar(char: Model)
		local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
		if not hum then return end
		-- A slow-loading character must not hijack binds from a newer spawn.
		if char ~= player.Character then return end
		_charTrove:Clean()
		local function syncHP()
			UIStore.Patch({
				PlayerHealth = math.max(0, math.floor(hum.Health)),
				PlayerHealthMax = math.max(1, math.floor(hum.MaxHealth)),
			})
		end
		syncHP()
		_charTrove:Connect(hum.HealthChanged, syncHP)
		_charTrove:Connect(hum:GetPropertyChangedSignal("MaxHealth"), syncHP)
	end
	if player.Character then
		task.spawn(onChar, player.Character)
	end
	_trove:Connect(player.CharacterAdded, onChar)
end

local function bindLeaderstats(player: Player)
	local function attach(folder: Instance)
		-- A replaced leaderstats folder retires the previous folder's binds.
		_statsTrove:Clean()
		local coins = folder:FindFirstChild(GameBridge.CONFIG.LeaderstatsCoinsName)
		if coins and (coins:IsA("IntValue") or coins:IsA("NumberValue")) then
			UIStore.Set("CurrencyBalance", (coins :: NumberValue).Value)
			_statsTrove:Connect((coins :: NumberValue).Changed, function(v) UIStore.Set("CurrencyBalance", v) end)
		end
		local wins = folder:FindFirstChild(GameBridge.CONFIG.LeaderstatsWinsName)
		if wins and (wins:IsA("IntValue") or wins:IsA("NumberValue")) then
			UIStore.Set("Wins", (wins :: NumberValue).Value)
			_statsTrove:Connect((wins :: NumberValue).Changed, function(v) UIStore.Set("Wins", v) end)
		end
	end
	local existing = player:FindFirstChild("leaderstats")
	if existing then
		attach(existing)
	end
	_trove:Connect(player.ChildAdded, function(child)
		if child.Name == "leaderstats" then
			attach(child)
		end
	end)
end

local function populatePreviewData()
	UIStore.Patch({
		ShopCatalog = {
			{ Id = "godzilla_classic", Name = "GODZILLA CLASSIC", Category = "MONSTERS", Rarity = "Mythic", Price = 0, Icon = "Monster", Owned = true, Equipped = true, Description = "King of Tokyo. Atomic Breath + Tail Whip + Stomp." },
			{ Id = "mecha_kaiju", Name = "MECHA-KAIJU MK.IV", Category = "MONSTERS", Rarity = "Mythic", Price = 2500, Icon = "MonsterActive", Owned = false, Equipped = false, Description = "Armored cyber-titan with plasma overload." },
			{ Id = "trail_neon_cyan", Name = "SHIBUYA NEON TRAIL", Category = "RUNNER TRAILS", Rarity = "Epic", Price = 650, Icon = "RunnerTrail", Owned = false, Equipped = false, Description = "High-voltage cyan ribbon behind parkour sprints." },
			{ Id = "dodge_phantom", Name = "PHANTOM AFTERIMAGE", Category = "DODGE FX", Rarity = "Rare", Price = 400, Icon = "DodgeFX", Owned = false, Equipped = false, Description = "Leaves a glowing hologram during air dashes." },
			{ Id = "punch_shock", Name = "KINETIC SHOCKWAVE", Category = "PUNCH VFX", Rarity = "Epic", Price = 800, Icon = "RunnerPunch", Owned = false, Equipped = false, Description = "Anime impact ring on fully charged Runner punches." },
			{ Id = "emote_roar", Name = "ALPHA ROAR", Category = "EMOTES", Rarity = "Rare", Price = 350, Icon = "KaijuRoar", Owned = true, Equipped = false, Description = "Victory roar with ground tremor VFX." },
			{ Id = "pass_kaiju_next", Name = "BE KAIJU NEXT ROUND", Category = "GAMEPASSES", Rarity = "Mythic", Price = 99, Icon = "VIP", Owned = false, Equipped = false, ProductKind = "DeveloperProduct", ProductId = 0, Description = "Guarantees priority Kaiju selection next round." },
		},
		LockerItems = {
			{ Id = "godzilla_classic", Name = "GODZILLA CLASSIC", Category = "MONSTERS", Icon = "Monster", Equipped = true },
			{ Id = "emote_roar", Name = "ALPHA ROAR", Category = "EMOTES", Icon = "KaijuRoar", Equipped = false },
		},
		Quests = {
			{ Id = "q_coins", Name = "Collect 25 Tokyo Coins", Progress = 18, Goal = 25, Reward = 250, Claimed = false },
			{ Id = "q_survive", Name = "Survive 3 Rounds as Runner", Progress = 3, Goal = 3, Reward = 500, Claimed = false },
			{ Id = "q_destroy", Name = "Reach 55% City Destruction", Progress = 32, Goal = 55, Reward = 600, Claimed = false },
		},
		Leaderboard = {
			{ Name = "KaijuKing_JP", Value = "142 WINS", Label = "#1" },
			{ Name = "ShibuyaRunner", Value = "119 WINS", Label = "#2" },
			{ Name = "NeonDasher", Value = "94 WINS", Label = "#3" },
			{ Name = "AtomicBreath99", Value = "78 WINS", Label = "#4" },
		},
	})
end

function GameBridge.Init()
	-- New generation orphans every stale waiter/request thread still alive.
	_generation += 1
	local gen = _generation
	_inflight = 0
	table.clear(_ledger)
	table.clear(_remoteWaiters)
	-- Initial synchronous sweep (never yields); then one 60 s waiter per
	-- missing slot so remotes created after the UI still come live.
	for logicalName, _ in pairs(GameBridge.CONFIG.Remotes) do
		refreshRemote(logicalName, gen, false)
	end
	for logicalName, _ in pairs(GameBridge.CONFIG.Remotes) do
		if _remotes[logicalName] == nil then
			spawnWaiter(logicalName, gen)
		end
	end

	-- Bind Attributes if present
	local hasLiveAttr = false
	local player = Players.LocalPlayer
	for storeKey, spec in pairs(GameBridge.CONFIG.AttributeBindings) do
		local target: Instance? = if spec.Source == "ReplicatedStorage" then ReplicatedStorage else player
		if target then
			local initial = target:GetAttribute(spec.Attribute)
			if initial ~= nil then
				hasLiveAttr = true
				UIStore.Set(storeKey, initial)
			end
			_trove:Connect(target:GetAttributeChangedSignal(spec.Attribute), function()
				local v = target:GetAttribute(spec.Attribute)
				if v ~= nil then
					UIStore.Set(storeKey, v)
				end
			end)
		end
	end

	local ss, rf = _remotes.StateSync, _remotes.RoundFeedback
	local hasLiveRemote = (ss ~= nil and ss:IsA("RemoteEvent")) or (rf ~= nil and rf:IsA("RemoteEvent"))
	GameBridge.IsPreview = GameBridge.CONFIG.ForcePreview or (not hasLiveRemote and not hasLiveAttr)

	-- StateSync/RoundFeedback inbound wiring happens inside refreshRemote,
	-- so both the Init sweep and late arrivals share one path.

	if player then
		if GameBridge.CONFIG.AutoBindHumanoid then
			bindHumanoid(player)
		end
		if GameBridge.CONFIG.AutoBindLeaderstats then
			bindLeaderstats(player)
		end
	end

	if GameBridge.IsPreview then
		populatePreviewData()
		-- Lightweight preview ticker (countdown + ability cooldowns)
		local accum = 0
		_trove:Connect(RunService.Heartbeat, function(dt: number)
			-- A late remote can flip the bridge live; stop simulating then.
			if not GameBridge.IsPreview then return end
			accum += dt
			if accum >= 0.25 then
				local step = accum
				accum = 0
				local t = (UIStore.Get("RoundTimeRemaining") or 0) - step
				if t >= 0 then
					UIStore.Set("RoundTimeRemaining", t)
				end
				-- Tick mock cooldowns (skipped entirely while none are active)
				local abilities = UIStore.Get("MonsterAbilities")
				if type(abilities) == "table" then
					local anyActive = false
					for _, ab in ipairs(abilities) do
						local rem = _mockCooldowns[ab.Id]
						if rem and rem > 0 then
							anyActive = true
							break
						end
					end
					if anyActive then
						local nextAbilities = cloneList(abilities)
						for _, ab in ipairs(nextAbilities) do
							local rem = _mockCooldowns[ab.Id]
							if rem and rem > 0 then
								rem = math.max(0, rem - step)
								if rem <= 0 then
									_mockCooldowns[ab.Id] = nil
								else
									_mockCooldowns[ab.Id] = rem
								end
								ab.Cooldown = rem
								ab.Ready = rem <= 0
							end
						end
						UIStore.Set("MonsterAbilities", nextAbilities)
					end
				end
			end
		end)
	end
end

--// =========================================================================
--// 4. OUTBOUND ACTIONS (respect custom ActionHandlers -> Remotes -> Preview)
--// =========================================================================
function GameBridge.RequestAbility(abilityId: string)
	if _actionHandlers.Ability then
		_actionHandlers.Ability(abilityId)
		return
	end
	if not GameBridge.IsPreview then
		local rem = _remotes.GodzillaCommandEvent
		if rem and rem:IsA("RemoteEvent") then
			(rem :: RemoteEvent):FireServer(abilityId)
		end
		return
	end
	-- Preview simulation
	if abilityId == "MODE" then
		local order = { ATOMIC = "FLAMES", FLAMES = "SHIN", SHIN = "ATOMIC" }
		local cur = UIStore.Get("BeamMode") or "ATOMIC"
		UIStore.Set("BeamMode", order[cur] or "ATOMIC")
		return
	end
	local abilities = UIStore.Get("MonsterAbilities")
	if type(abilities) == "table" then
		local nextAbilities = cloneList(abilities)
		for _, ab in ipairs(nextAbilities) do
			if ab.Id == abilityId and ab.Ready then
				_mockCooldowns[abilityId] = ab.CooldownMax
				ab.Cooldown = ab.CooldownMax
				ab.Ready = false
				UIStore.Set("MonsterAbilities", nextAbilities)
				if abilityId == "BREATH" then
					GameBridge.MockFireBeam()
				end
				break
			end
		end
	end
end

function GameBridge.RequestRunnerAction(actionId: string)
	if _actionHandlers.RunnerAction then
		_actionHandlers.RunnerAction(actionId)
		return
	end
	if not GameBridge.IsPreview then
		local rem = _remotes.RunnerAction
		if rem and rem:IsA("RemoteEvent") then
			(rem :: RemoteEvent):FireServer(actionId)
		end
		return
	end
	if actionId == "DASH" then
		UIStore.Patch({ MovementState = "DODGE", MovementSpeed = 48, DashCooldown = 0 })
		task.delay(1.2, function()
			UIStore.Patch({ MovementState = "SPRINT", MovementSpeed = 28, DashCooldown = 1 })
		end)
	elseif actionId == "SLIDE" then
		UIStore.Patch({ MovementState = "SLIDE", MovementSpeed = 38 })
		task.delay(0.8, function()
			UIStore.Patch({ MovementState = "SPRINT", MovementSpeed = 26 })
		end)
	end
end

function GameBridge.RequestPunch(charge: number, released: boolean)
	if _actionHandlers.Punch then
		_actionHandlers.Punch(charge, released)
		return
	end
	if not GameBridge.IsPreview then
		local rem = _remotes.PunchRemote
		if rem and rem:IsA("RemoteEvent") then
			(rem :: RemoteEvent):FireServer(charge, released)
		end
		return
	end
	UIStore.Patch({
		PunchCharge = if released then 0 else charge,
		PunchState = if released then "IDLE" elseif charge >= 0.9 then "MAX" elseif charge >= 0.5 then "HEAVY" else "LIGHT",
	})
end

function GameBridge.RequestPurchase(itemId: string): { Success: boolean, Message: string? }
	if _actionHandlers.Purchase then
		return emitIfSuccess("PurchaseMade", { ItemId = itemId }, _actionHandlers.Purchase(itemId))
	end
	if not GameBridge.IsPreview then
		local rem = _remotes.PurchaseItem
		if rem and rem:IsA("RemoteFunction") then
			local fn = rem :: RemoteFunction
			invokeTracked("PURCHASE/" .. itemId, function()
				return pcall(function() return fn:InvokeServer(itemId) end)
			end, { ItemId = itemId })
			return { Success = false, Message = "Purchase pending..." }
		end
		return { Success = false, Message = "Shop service unavailable." }
	end
	local catalog = UIStore.Get("ShopCatalog") or {}
	local balance = UIStore.Get("CurrencyBalance") or 0
	for i, item in ipairs(catalog) do
		if item.Id == itemId then
			if item.Owned then return { Success = false, Message = "Already owned." } end
			if balance < item.Price then return { Success = false, Message = "Not enough coins." } end
			local nextCatalog = cloneList(catalog)
			local nextItem = nextCatalog[i]
			nextItem.Owned = true
			UIStore.Patch({ CurrencyBalance = balance - item.Price, ShopCatalog = nextCatalog })
			local locker = UIStore.Get("LockerItems") or {}
			local nextLocker = cloneList(locker)
			table.insert(nextLocker, { Id = item.Id, Name = item.Name, Category = item.Category, Icon = item.Icon, Equipped = false })
			UIStore.Set("LockerItems", nextLocker)
			return emitIfSuccess("PurchaseMade", { ItemId = itemId, Price = item.Price }, { Success = true, Message = "Purchased (Preview)!" })
		end
	end
	return { Success = false, Message = "Item not found." }
end

function GameBridge.RequestEquip(itemId: string, category: string): { Success: boolean, Message: string? }
	if _actionHandlers.Equip then
		return emitIfSuccess("ItemEquipped", { ItemId = itemId, Category = category }, _actionHandlers.Equip(itemId, category))
	end
	if not GameBridge.IsPreview then
		local rem = _remotes.EquipItem
		if rem and rem:IsA("RemoteFunction") then
			local fn = rem :: RemoteFunction
			invokeTracked("EQUIP/" .. category .. "/" .. itemId, function()
				return pcall(function() return fn:InvokeServer(itemId, category) end)
			end, { ItemId = itemId, Category = category })
			return { Success = false, Message = "Equip pending..." }
		end
		return { Success = false, Message = "Equip service unavailable." }
	end
	local locker = UIStore.Get("LockerItems") or {}
	local nextLocker = cloneList(locker)
	for _, item in ipairs(nextLocker) do
		if item.Category == category then
			item.Equipped = (item.Id == itemId)
		end
	end
	UIStore.Set("LockerItems", nextLocker)
	return emitIfSuccess("ItemEquipped", { ItemId = itemId, Category = category }, { Success = true, Message = "Equipped (Preview)." })
end

function GameBridge.RequestClaimQuest(questId: string): { Success: boolean, Message: string? }
	if _actionHandlers.ClaimQuest then
		return emitIfSuccess("QuestClaimed", { QuestId = questId }, _actionHandlers.ClaimQuest(questId))
	end
	if not GameBridge.IsPreview then
		local rem = _remotes.ClaimQuest
		if rem and rem:IsA("RemoteFunction") then
			local fn = rem :: RemoteFunction
			invokeTracked("CLAIM/" .. questId, function()
				return pcall(function() return fn:InvokeServer(questId) end)
			end, { QuestId = questId })
			return { Success = false, Message = "Claim pending..." }
		end
		return { Success = false, Message = "Quest service unavailable." }
	end
	local quests = UIStore.Get("Quests") or {}
	for i, q in ipairs(quests) do
		if q.Id == questId then
			if q.Claimed then return { Success = false, Message = "Already claimed." } end
			if q.Progress < q.Goal then return { Success = false, Message = "Quest not complete." } end
			local nextQuests = cloneList(quests)
			local nextQuest = nextQuests[i]
			nextQuest.Claimed = true
			UIStore.Patch({
				CurrencyBalance = (UIStore.Get("CurrencyBalance") or 0) + (q.Reward or 0),
				Quests = nextQuests,
			})
			return emitIfSuccess("QuestClaimed", { QuestId = questId, Reward = q.Reward }, { Success = true, Message = "+" .. tostring(q.Reward) .. " Coins!" })
		end
	end
	return { Success = false, Message = "Quest not found." }
end

function GameBridge.RequestInstantRequeue()
	if _actionHandlers.InstantRequeue then
		_actionHandlers.InstantRequeue()
		return
	end
	local r = _remotes.ReturnToLobby
	if r and r:IsA("RemoteEvent") and not GameBridge.IsPreview then
		r:FireServer("REQUEUE")
		return
	end
	UIStore.Patch({ RoundPhase = "DEPLOYING", RoundTimeRemaining = 3 })
end

function GameBridge.RequestReturnToLobby()
	if _actionHandlers.ReturnToLobby then
		_actionHandlers.ReturnToLobby()
		return
	end
	if not GameBridge.IsPreview then
		local rem = _remotes.ReturnToLobby
		if rem and rem:IsA("RemoteEvent") then
			(rem :: RemoteEvent):FireServer()
		end
		return
	end
	UIStore.Patch({ PlayerRole = "LOBBY", RoundPhase = "INTERMISSION", RoundTimeRemaining = 30 })
end

--// PREVIEW MOCK HELPERS ----------------------------------------------------
function GameBridge.MockCollectCoin()
	local c = math.min(UIStore.Get("RunnerCoinsMax") or 25, (UIStore.Get("RunnerCoins") or 0) + 1)
	UIStore.Patch({
		RunnerCoins = c,
		CurrencyBalance = (UIStore.Get("CurrencyBalance") or 0) + 25,
		FlowMomentum = math.min(1, (UIStore.Get("FlowMomentum") or 0) + 0.18),
	})
	UIStore.EmitEvent("CoinCollected", { Amount = 1, Bonus = 25 })
end

function GameBridge.MockTakeDamage()
	local hp = math.max(0, (UIStore.Get("PlayerHealth") or 100) - 25)
	UIStore.Patch({ PlayerHealth = hp, MonsterProximity = 0.85, MonsterDistance = 28 })
	UIStore.EmitEvent("DamageTaken", { Amount = 25, Source = "CLAW" })
	task.delay(1.8, function()
		UIStore.Patch({ MonsterProximity = 0.2, MonsterDistance = 140 })
	end)
end

function GameBridge.MockIncreaseDestruction()
	local d = math.min(55, (UIStore.Get("CityDestruction") or 0) + 7.5)
	UIStore.Patch({
		CityDestruction = d,
		MonsterRampage = math.min(1, (UIStore.Get("MonsterRampage") or 0) + 0.22),
	})
	UIStore.EmitEvent("KillFeed", { Killer = "GODZILLA", Victim = "Shibuya Tower", Kind = "CITY" })
end

function GameBridge.MockFireBeam()
	UIStore.Patch({ BeamState = "CHARGING", BeamHeat = 0.35 })
	task.delay(0.5, function()
		UIStore.Patch({ BeamState = "FIRING", BeamHeat = 0.85, BeamFuel = 0.45 })
		task.delay(1.1, function()
			UIStore.Patch({ BeamState = "COOLING", BeamHeat = 0.2, BeamFuel = 0.7 })
			task.delay(0.9, function()
				UIStore.Patch({ BeamState = "READY", BeamHeat = 0, BeamFuel = 1 })
			end)
		end)
	end)
end

function GameBridge.Destroy()
	-- Bump first: in-flight waiter/request threads self-abort on wake.
	_generation += 1
	_trove:Destroy()
	table.clear(_remotes)
	table.clear(_actionHandlers)
	table.clear(_wiredEvents)
	table.clear(_ledger)
	table.clear(_remoteWaiters)
	_inflight = 0
end

return GameBridge
