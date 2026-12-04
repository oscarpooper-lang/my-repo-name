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
	AutoBindHumanoid = true,
	AutoBindLeaderstats = true,
	LeaderstatsCoinsName = "Coins",
	LeaderstatsWinsName = "Wins",
}

GameBridge.IsPreview = false
local _trove = Trove.New()
local _remotes: { [string]: Instance } = {}
local _actionHandlers: { [string]: (...any) -> any } = {}
local _mockCooldowns: { [string]: number } = {}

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

local function validateAndNormalize(patch: { [string]: any }): { [string]: any }
	local normalized: { [string]: any } = {}
	for k, v in pairs(patch) do
		local mapped = GameBridge.CONFIG.SnapshotFieldMap[k] or k
		local expected = SNAPSHOT_SCHEMA[mapped]
		if expected == nil or type(v) == expected then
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
local function findRemote(name: string?): Instance?
	if not name or name == "" then
		return nil
	end
	local found = ReplicatedStorage:FindFirstChild(name, true)
	if found and (found:IsA("RemoteEvent") or found:IsA("RemoteFunction")) then
		return found
	end
	return nil
end

local function bindHumanoid(player: Player)
	local function onChar(char: Model)
		local hum = char:WaitForChild("Humanoid", 5) :: Humanoid?
		if not hum then return end
		local function syncHP()
			UIStore.Patch({
				PlayerHealth = math.max(0, math.floor(hum.Health)),
				PlayerHealthMax = math.max(1, math.floor(hum.MaxHealth)),
			})
		end
		syncHP()
		_trove:Connect(hum.HealthChanged, syncHP)
		_trove:Connect(hum:GetPropertyChangedSignal("MaxHealth"), syncHP)
	end
	if player.Character then
		task.spawn(onChar, player.Character)
	end
	_trove:Connect(player.CharacterAdded, onChar)
end

local function bindLeaderstats(player: Player)
	local function attach(folder: Instance)
		local coins = folder:FindFirstChild(GameBridge.CONFIG.LeaderstatsCoinsName)
		if coins and (coins:IsA("IntValue") or coins:IsA("NumberValue")) then
			UIStore.Set("CurrencyBalance", (coins :: NumberValue).Value)
			_trove:Connect((coins :: NumberValue).Changed, function(v) UIStore.Set("CurrencyBalance", v) end)
		end
		local wins = folder:FindFirstChild(GameBridge.CONFIG.LeaderstatsWinsName)
		if wins and (wins:IsA("IntValue") or wins:IsA("NumberValue")) then
			UIStore.Set("Wins", (wins :: NumberValue).Value)
			_trove:Connect((wins :: NumberValue).Changed, function(v) UIStore.Set("Wins", v) end)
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
	for logicalName, remoteName in pairs(GameBridge.CONFIG.Remotes) do
		local found = findRemote(remoteName)
		if found then
			_remotes[logicalName] = found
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

	local hasLiveRemote = (_remotes.StateSync ~= nil) or (_remotes.RoundFeedback ~= nil)
	GameBridge.IsPreview = GameBridge.CONFIG.ForcePreview or (not hasLiveRemote and not hasLiveAttr)

	if _remotes.StateSync and _remotes.StateSync:IsA("RemoteEvent") then
		_trove:Connect((_remotes.StateSync :: RemoteEvent).OnClientEvent, function(snapshot: any)
			if type(snapshot) == "table" then
				GameBridge.PushState(snapshot)
			end
		end)
	end

	if _remotes.RoundFeedback and _remotes.RoundFeedback:IsA("RemoteEvent") then
		_trove:Connect((_remotes.RoundFeedback :: RemoteEvent).OnClientEvent, function(eventName: any, payload: any)
			if type(eventName) == "string" then
				UIStore.EmitEvent(eventName, payload)
			end
		end)
	end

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
			local ok, res = pcall(function() return (rem :: RemoteFunction):InvokeServer(itemId) end)
			if ok and type(res) == "table" then
				return emitIfSuccess("PurchaseMade", { ItemId = itemId }, res)
			end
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
			local ok, res = pcall(function() return (rem :: RemoteFunction):InvokeServer(itemId, category) end)
			if ok and type(res) == "table" then
				return emitIfSuccess("ItemEquipped", { ItemId = itemId, Category = category }, res)
			end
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
			local ok, res = pcall(function() return (rem :: RemoteFunction):InvokeServer(questId) end)
			if ok and type(res) == "table" then
				return emitIfSuccess("QuestClaimed", { QuestId = questId }, res)
			end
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
	_trove:Destroy()
	table.clear(_remotes)
	table.clear(_actionHandlers)
end

return GameBridge
