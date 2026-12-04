--!strict
--[[
	RUN FROM MONSTERS — UINetwork.luau
	ReplicatedStorage > RUN_FROM_MONSTERS_UI > UINetwork (ModuleScript)

	Remote discovery, state synchronization, safe messaging, preview fallbacks.
	UI never modifies authoritative gameplay state directly. All writes go
	through validated remotes; in preview mode writes are isolated mocks.

	Expected remotes (all optional — missing => preview mode):
	  PunchRemote (RemoteEvent)       — punch charge/release
	  GodzillaCommandEvent (RemoteEvent) — monster abilities / beam
	  RoundFeedback (RemoteEvent)     — round events, kill feed, results
	  StateSync (RemoteEvent)         — authoritative state snapshots
	  GameConfig (ModuleScript)       — tuning constants
	  leaderstats (Folder)            — Coins / Wins
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

export type RoleName = "RUNNER" | "MONSTER" | "SPECTATOR" | "LOBBY"
export type PhaseName = "WAITING" | "INTERMISSION" | "DEPLOYING" | "ACTIVE" | "ENDED"

export type UIState = {
	PlayerRole: RoleName,
	RoundPhase: PhaseName,
	RoundTimeRemaining: number,
	RoundTimeTotal: number,
	CityDestruction: number, -- 0..55
	RunnerCoins: number,
	RunnerCoinsMax: number,
	AliveRunnerCount: number,
	PlayerHealth: number,
	PlayerHealthMax: number,
	MovementState: string,
	MovementSpeed: number,
	FlowMomentum: number, -- 0..1
	DashCooldown: number, -- 0..1 (1 = ready)
	PunchCharge: number, -- 0..1
	PunchState: string, -- IDLE | LIGHT | HEAVY | MAX
	MonsterAbilities: {[string]: {Cooldown: number, CooldownMax: number, Ready: boolean}},
	BeamState: string, -- READY | CHARGING | FIRING | COOLING | RECHARGING
	BeamHeat: number, -- 0..1
	BeamFuel: number, -- 0..1
	MonsterRampage: number, -- 0..1
	MonsterChance: number, -- 0..100
	CurrencyBalance: number,
	Wins: number,
	PremiumBalance: number,
	SpectatorTarget: string?,
	SpectatorMode: string, -- FOLLOW | FREE
	EquippedCosmetics: {[string]: string},
	Settings: {[string]: any},
	MonsterProximity: number, -- 0..1 (1 = on top of player)
	MonsterDistance: number, -- studs
	RoundWinner: string?,
	RoundResults: {[string]: any}?,
}

export type Listener = (newValue: any, oldValue: any) -> ()

local Network = {}

Network._listeners = {}
Network._connections = {}
Network._remotes = {}
Network._state = {} :: any
Network._destroyed = false
Network.IsPreview = false
Network.IsServerTimeSynced = false
Network._serverTimeOffset = 0
Network._mockTimer = 0
Network._mockCooldowns = {} :: {[string]: number}
Network._mockBeamVersion = 0

local DEFAULT_STATE: UIState = {
	PlayerRole = "LOBBY",
	RoundPhase = "INTERMISSION",
	RoundTimeRemaining = 30,
	RoundTimeTotal = 30,
	CityDestruction = 0,
	RunnerCoins = 0,
	RunnerCoinsMax = 25,
	AliveRunnerCount = 6,
	PlayerHealth = 100,
	PlayerHealthMax = 100,
	MovementState = "IDLE",
	MovementSpeed = 0,
	FlowMomentum = 0,
	DashCooldown = 1,
	PunchCharge = 0,
	PunchState = "IDLE",
	MonsterAbilities = {
		CLAW = {Cooldown = 0, CooldownMax = 1.2, Ready = true},
		TAIL = {Cooldown = 0, CooldownMax = 3, Ready = true},
		BEAM = {Cooldown = 0, CooldownMax = 8, Ready = true},
		POSE = {Cooldown = 0, CooldownMax = 12, Ready = true},
	},
	BeamState = "READY",
	BeamHeat = 0,
	BeamFuel = 1,
	MonsterRampage = 0,
	MonsterChance = 24,
	CurrencyBalance = 1250,
	Wins = 7,
	PremiumBalance = 0,
	SpectatorTarget = nil,
	SpectatorMode = "FOLLOW",
	EquippedCosmetics = {},
	Settings = {
		MasterVolume = 0.8,
		SFXVolume = 0.9,
		MusicVolume = 0.6,
		LowDebrisMode = false,
		AnimeOutlines = true,
		VFXQuality = true,
		ScreenShake = "LOW",
		ShiftLockDefault = false,
		HideParkourHUD = false,
		ShowControlsHints = true,
	},
	MonsterProximity = 0,
	MonsterDistance = 999,
	RoundWinner = nil,
	RoundResults = nil,
}

--// DISCOVERY -------------------------------------------------------------

local function findRemote(name: string): Instance?
	-- Search ReplicatedStorage recursively (remotes may be nested)
	local found = ReplicatedStorage:FindFirstChild(name, true)
	if found and (found:IsA("RemoteEvent") or found:IsA("RemoteFunction") or found:IsA("ModuleScript")) then
		return found
	end
	-- Also check PlayerGui / workspace fallbacks used in some projects
	local pg = Players.LocalPlayer and Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if pg then
		found = pg:FindFirstChild(name, true)
		if found then
			return found
		end
	end
	return nil
end

function Network.Discover(): boolean
	Network._remotes["PunchRemote"] = findRemote("PunchRemote")
	Network._remotes["GodzillaCommandEvent"] = findRemote("GodzillaCommandEvent")
	Network._remotes["RoundFeedback"] = findRemote("RoundFeedback")
	Network._remotes["StateSync"] = findRemote("StateSync")
	Network._remotes["GameConfig"] = findRemote("GameConfig")
	for _, name in ipairs({"PurchaseItem", "EquipItem", "ReturnToLobby", "RunnerAction", "ClaimQuest"}) do
		Network._remotes[name] = findRemote(name)
	end

	local stateRemote = Network._remotes["StateSync"]
	local feedbackRemote = Network._remotes["RoundFeedback"]
	local hasCore = (stateRemote ~= nil and stateRemote:IsA("RemoteEvent")) or (feedbackRemote ~= nil and feedbackRemote:IsA("RemoteEvent"))
	Network.IsPreview = not hasCore
	if not Network.IsPreview then
		Network._state.CurrencyBalance = 0
		Network._state.Wins = 0
	end

	-- leaderstats check (informational only)
	local player = Players.LocalPlayer
	if player then
		local ls = player:FindFirstChild("leaderstats")
		if ls then
			local coins = ls:FindFirstChild("Coins")
			local wins = ls:FindFirstChild("Wins")
			if coins and coins:IsA("IntValue") then
				Network._state.CurrencyBalance = coins.Value
			end
			if wins and wins:IsA("IntValue") then
				Network._state.Wins = wins.Value
			end
		end
	end

	return Network.IsPreview
end

function Network.GetRemote(name: string): Instance?
	return Network._remotes[name]
end

function Network.HasRemote(name: string): boolean
	return Network._remotes[name] ~= nil
end

--// STATE -----------------------------------------------------------------

function Network.Init()
	Network._state = table.clone(DEFAULT_STATE)
	-- Deep-clone nested tables so defaults are never mutated
	Network._state.MonsterAbilities = {
		CLAW = {Cooldown = 0, CooldownMax = 1.2, Ready = true},
		TAIL = {Cooldown = 0, CooldownMax = 3, Ready = true},
		BEAM = {Cooldown = 0, CooldownMax = 8, Ready = true},
		POSE = {Cooldown = 0, CooldownMax = 12, Ready = true},
	}
	Network._state.Settings = table.clone(DEFAULT_STATE.Settings)
	Network._state.EquippedCosmetics = {}
	Network.Discover()
	if not Network.IsPreview then
		Network._state.RoundPhase = "WAITING"
		Network._state.RoundTimeRemaining = 0
		Network._state.RoundTimeTotal = 0
		Network._state.AliveRunnerCount = 0
		Network._state.MonsterChance = 0
		-- Preserve real leaderstats values, if discovered.
	end
	if Network.IsPreview then
		Network.SetLocal("Quests", {
			{Id="preview_collect", Name="Collect 5 coins", Progress=5, Goal=5, Reward=150, Claimed=false},
			{Id="preview_survive", Name="Survive 3 rounds", Progress=1, Goal=3, Reward=300, Claimed=false},
		})
		Network.SetLocal("LockerItems", {
			{Id="godzilla_classic", Name="GODZILLA CLASSIC", Category="MONSTERS", Icon="Monster"},
			{Id="emote_roar", Name="KAIJU ROAR EMOTE", Category="EMOTES / VICTORY", Icon="Pose"},
		})
		Network.SetLocal("EquippedCosmetics", {MONSTERS="godzilla_classic"})
		Network.SetLocal("Leaderboard", {
			{Name="Aiko (preview)", Value=28, Label="WINS"},
			{Name="Kenji (preview)", Value=21, Label="WINS"},
			{Name="You (preview)", Value=7, Label="WINS"},
		})
	end
	Network._bindStateSync()
	Network._bindRoundFeedback()
	Network._startServerClock()
end

function Network.GetState(): UIState
	return Network._state
end

function Network.Get(key: string): any
	return (Network._state :: any)[key]
end

local function fireChanged(key: string, newValue: any, oldValue: any)
	local event = Network._listeners[key]
	if event then event:Fire(newValue, oldValue) end
	local wildcard = Network._listeners["*"]
	if wildcard then wildcard:Fire(key, newValue, oldValue) end
end

function Network.OnChanged(key: string, callback: Listener): RBXScriptConnection
	local event = Network._listeners[key]
	if not event then
		event = Instance.new("BindableEvent")
		Network._listeners[key] = event
	end
	return event.Event:Connect(callback)
end

function Network.SetLocal(key: string, value: any)
	if Network._destroyed then return end
	local old = (Network._state :: any)[key]
	if old == value then return end
	(Network._state :: any)[key] = value
	fireChanged(key, value, old)
end

function Network.SetMany(values: {[string]: any})
	if Network._destroyed then return end
	for k, v in pairs(values) do
		Network.SetLocal(k, v)
	end
end

local _uiStoreRef: any = nil
local function getUIStore(): any
	if _uiStoreRef ~= nil then return _uiStoreRef end
	pcall(function()
		local root = ReplicatedStorage:FindFirstChild("RUN_FROM_MONSTERS_UI")
		local core = root and root:FindFirstChild("Core")
		local mod = core and core:FindFirstChild("UIStore")
		if mod then
			_uiStoreRef = require(mod :: any)
		end
	end)
	return _uiStoreRef
end

local _lastSnapshotAt = 0
local SNAPSHOT_CLAMP_SEC = 1 / 20

function Network._applyServerSnapshot(data: {[string]: any})
	if type(data) ~= "table" then return end
	local now = os.clock()
	if (now - _lastSnapshotAt) < SNAPSHOT_CLAMP_SEC and data.RoundPhase == nil and data.PlayerRole == nil then
		return
	end
	_lastSnapshotAt = now
	if data.ServerTime and type(data.ServerTime) == "number" and data.ServerTime == data.ServerTime then
		Network._serverTimeOffset = data.ServerTime - workspace:GetServerTimeNow()
		Network.IsServerTimeSynced = true
	end
	local diffPatch: {[string]: any} = {}
	for k, v in pairs(data) do
		if k ~= "ServerTime" then
			if type(v) == "number" and v ~= v then
				continue
			end
			Network.SetLocal(k, v)
			diffPatch[k] = v
		end
	end
	local store = getUIStore()
	if store and type(store.DiffPatch) == "function" and next(diffPatch) ~= nil then
		store.DiffPatch(diffPatch)
	end
end

function Network.GetSyncedTime(): number
	-- Returns server time estimate; falls back to local clock in preview
	return workspace:GetServerTimeNow() + Network._serverTimeOffset
end

function Network.GetTimeRemaining(): number
	-- Prefer server-synced remaining if provided; else local countdown
	local remaining = Network._state.RoundTimeRemaining or 0
	return math.max(0, remaining)
end

--// SAFE MESSAGING --------------------------------------------------------

function Network.FireServer(remoteName: string, ...: any): boolean
	if Network.IsPreview then return true end
	local remote = Network._remotes[remoteName]
	if not remote or not remote:IsA("RemoteEvent") then
		if Network.IsPreview then
			-- Preview: log only, never pretend authority
			-- print("[UINetwork][Preview] FireServer " .. remoteName)
			return true
		end
		return false
	end
	local args = table.pack(...)
	local ok, err = pcall(function()
		(remote :: RemoteEvent):FireServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		warn("[UINetwork] FireServer failed " .. remoteName .. ": " .. tostring(err))
		return false
	end
	return true
end

function Network.InvokeServer(remoteName: string, ...: any): (boolean, any)
	if Network.IsPreview then return true, {Success = true, Preview = true} end
	local remote = Network._remotes[remoteName]
	if not remote or not remote:IsA("RemoteFunction") then
		if Network.IsPreview then
			return true, {Success = true, Preview = true}
		end
		return false, "Remote not found: " .. remoteName
	end
	local args = table.pack(...)
	local ok, result = pcall(function()
		return (remote :: RemoteFunction):InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not ok then
		return false, tostring(result)
	end
	return true, result
end

--// GAMEPLAY REQUESTS (UI -> Server) --------------------------------------
-- Each follows: Input -> Controller -> Validation -> Action -> State -> Visual
-- UI calls these; it never sets authoritative values directly.

function Network.RequestPunch(charge: number, released: boolean): boolean
	-- Validation (client-side sanity only; server re-validates)
	charge = math.clamp(charge, 0, 1)
	return Network.FireServer("PunchRemote", charge, released)
end

function Network.RequestAbility(ability: string): boolean
	if ability ~= "CLAW" and ability ~= "TAIL" and ability ~= "BEAM" and ability ~= "POSE" then
		return false
	end
	-- Client-side cooldown gate (server is authoritative)
	local ab = Network._state.MonsterAbilities[ability]
	if ab and not ab.Ready then
		return false
	end
	if Network.IsPreview then
		Network.MockTriggerCooldown(ability)
		if ability == "BEAM" then Network.MockFireBeam() end
		return true
	end
	return Network.FireServer("GodzillaCommandEvent", ability)
end

function Network.RequestPurchase(itemId: string, price: number): (boolean, string)
	if Network.IsPreview then
		-- Preview purchase: isolated mock, never grants real items
		if Network._state.CurrencyBalance < price then
			return false, "Not enough coins (preview)."
		end
		Network.SetLocal("CurrencyBalance", Network._state.CurrencyBalance - price)
		return true, "Preview purchase complete."
	end
	-- Production: server validates currency + ownership
	local ok, result = Network.InvokeServer("PurchaseItem", itemId)
	if ok and type(result) == "table" and (result :: any).Success then
		return true, tostring((result :: any).Message or "Purchased!")
	end
	return false, tostring(result or "Purchase failed.")
end

function Network.RequestEquip(itemId: string, category: string): (boolean, string)
	if Network.IsPreview then
		local eq = table.clone(Network._state.EquippedCosmetics)
		eq[category] = itemId
		Network.SetLocal("EquippedCosmetics", eq)
		return true, "Equipped (preview)."
	end
	local ok, result = Network.InvokeServer("EquipItem", itemId, category)
	if ok and type(result) == "table" and (result :: any).Success then
		return true, "Equipped!"
	end
	return false, tostring(result or "Equip failed.")
end

function Network.RequestQuestClaim(id: string): (boolean, string)
	if type(id) ~= "string" or #id == 0 or #id > 128 then return false, "Invalid quest." end
	if Network.IsPreview then
		local quests = Network.Get("Quests")
		if type(quests) ~= "table" then return false, "Quest unavailable." end
		local copy: {any} = table.clone(quests :: {any})
		for i, item in ipairs(copy) do
			if item.Id == id and not item.Claimed and item.Progress >= item.Goal then
				local changed = table.clone(item)
				changed.Claimed = true
				copy[i] = changed
				Network.SetLocal("CurrencyBalance", Network.Get("CurrencyBalance") + (changed.Reward or 0))
				Network.SetLocal("Quests", copy)
				return true, "Claimed in preview only."
			end
		end
		return false, "Not ready or already claimed."
	end
	local ok, result = Network.InvokeServer("ClaimQuest", id)
	if ok and type(result) == "table" and result.Success == true then
		return true, tostring(result.Message or "Claim accepted; awaiting server update.")
	end
	return false, if type(result) == "table" then tostring(result.Message or "Claim failed.") else tostring(result or "Claim failed.")
end

function Network.RequestSpectator(target: string?, mode: string?): boolean
	Network.SetLocal("SpectatorTarget", target)
	if mode then
		Network.SetLocal("SpectatorMode", mode)
	end
	-- Camera control is handled by the game's spectator controller;
	-- UI only publishes intent via state.
	return true
end

function Network.RequestReturnToLobby(): boolean
	return Network.FireServer("ReturnToLobby")
end

--// REMOTE BINDINGS -------------------------------------------------------

function Network._bindStateSync()
	local remote = Network._remotes["StateSync"]
	if remote and remote:IsA("RemoteEvent") then
		local conn = (remote :: RemoteEvent).OnClientEvent:Connect(function(data: any)
			if type(data) == "table" then
				Network._applyServerSnapshot(data)
			end
		end)
		table.insert(Network._connections, conn)
	end
end

function Network._bindRoundFeedback()
	local remote = Network._remotes["RoundFeedback"]
	if remote and remote:IsA("RemoteEvent") then
		local conn = (remote :: RemoteEvent).OnClientEvent:Connect(function(eventName: string, payload: any)
			if eventName == "CoinPickup" and type(payload) == "table" then
				Network.SetLocal("RunnerCoins", payload.Coins or Network._state.RunnerCoins)
				Network.SetLocal("CurrencyBalance", payload.Balance or Network._state.CurrencyBalance)
				Network.SetLocal("CoinPickupEvent", payload)
			elseif eventName == "Damage" and type(payload) == "table" then
				if type(payload.Health) == "number" then Network.SetLocal("PlayerHealth", payload.Health) end
				Network.SetLocal("DamageEvent", payload)
			elseif eventName == "PlayerEliminated" then
				local alive = Network._state.AliveRunnerCount - 1
				Network.SetLocal("AliveRunnerCount", math.max(0, alive))
			elseif eventName == "CityDestruction" and type(payload) == "table" then
				Network.SetLocal("CityDestruction", payload.Value or Network._state.CityDestruction)
			elseif eventName == "RoundResults" and type(payload) == "table" then
				Network.SetLocal("RoundResults", payload)
				Network.SetLocal("RoundWinner", payload.Winner)
			elseif eventName == "KillFeed" then
				-- Views subscribe via OnChanged("KillFeedEvent", ...)
				Network.SetLocal("KillFeedEvent", payload)
			end
		end)
		table.insert(Network._connections, conn)
	end
end

function Network._startServerClock()
	-- Lightweight local countdown ticker ONLY in preview (server drives production).
	-- Uses a single Heartbeat connection; disconnected on Destroy.
	if not Network.IsPreview then
		return
	end
	local pending = 0
	local conn = RunService.Heartbeat:Connect(function(dt: number)
		if Network._destroyed then return end
		pending += dt
		if pending >= 0.25 then
			local remaining = math.max(0, Network._state.RoundTimeRemaining - pending)
			pending = 0
			Network.SetLocal("RoundTimeRemaining", remaining)
			if next(Network._mockCooldowns) then
				local copy = table.clone(Network._state.MonsterAbilities)
				for id, endsAt in pairs(Network._mockCooldowns) do
					local old = copy[id]
					local remainingCooldown = math.max(0, endsAt - os.clock())
					copy[id] = {Cooldown = remainingCooldown, CooldownMax = old.CooldownMax, Ready = remainingCooldown <= 0}
					if remainingCooldown <= 0 then Network._mockCooldowns[id] = nil end
				end
				Network.SetLocal("MonsterAbilities", copy)
			end
		end
	end)
	table.insert(Network._connections, conn)
end

--// PREVIEW MOCK ACTIONS --------------------------------------------------
-- Isolated from production. Only callable when IsPreview == true.
-- These simulate gameplay so every screen can be tested in Baseplate.

function Network.MockCollectCoin(amount: number?)
	if not Network.IsPreview then return end
	amount = amount or 10
	local newCoins = math.min(Network._state.RunnerCoinsMax, Network._state.RunnerCoins + 1)
	Network.SetLocal("RunnerCoins", newCoins)
	Network.SetLocal("CurrencyBalance", Network._state.CurrencyBalance + amount)
	Network.SetLocal("CoinPickupEvent", {Amount = amount, Coins = newCoins, Max = Network._state.RunnerCoinsMax})
end

function Network.MockTakeDamage(amount: number?)
	if not Network.IsPreview then return end
	amount = amount or 15
	local hp = math.max(0, Network._state.PlayerHealth - amount)
	Network.SetLocal("PlayerHealth", hp)
	Network.SetLocal("DamageEvent", {Amount = amount, Health = hp})
end

function Network.MockRestoreHealth(amount: number?)
	if not Network.IsPreview then return end
	amount = amount or 25
	local hp = math.min(Network._state.PlayerHealthMax, Network._state.PlayerHealth + amount)
	Network.SetLocal("PlayerHealth", hp)
end

function Network.MockEliminateRunner()
	if not Network.IsPreview then return end
	Network.SetLocal("AliveRunnerCount", math.max(0, Network._state.AliveRunnerCount - 1))
	Network.SetLocal("KillFeedEvent", {Type = "Elimination", Text = "GODZILLA eliminated a Runner"})
end

function Network.MockIncreaseDestruction(amount: number?)
	if not Network.IsPreview then return end
	amount = amount or 5
	local v = math.min(55, Network._state.CityDestruction + amount)
	Network.SetLocal("CityDestruction", v)
	if v >= 25 then
		Network.SetLocal("KillFeedEvent", {Type = "Destruction", Text = string.format("%.0f%% City Destroyed!", v)})
	end
end

function Network.MockSetPhase(phase: PhaseName, time: number?)
	if not Network.IsPreview then return end
	Network.SetLocal("RoundPhase", phase)
	if time then
		Network.SetLocal("RoundTimeRemaining", time)
		Network.SetLocal("RoundTimeTotal", time)
	end
end

function Network.MockSetRole(role: RoleName)
	if not Network.IsPreview then return end
	Network.SetLocal("PlayerRole", role)
end

function Network.MockChargePunch(value: number)
	if not Network.IsPreview then return end
	value = math.clamp(value, 0, 1)
	Network.SetLocal("PunchCharge", value)
	local state = "IDLE"
	if value >= 1 then
		state = "MAX"
	elseif value >= 0.6 then
		state = "HEAVY"
	elseif value > 0.05 then
		state = "LIGHT"
	end
	Network.SetLocal("PunchState", state)
end

function Network.MockFireBeam()
	if not Network.IsPreview then return end
	Network._mockBeamVersion += 1
	local version = Network._mockBeamVersion
	Network.SetLocal("BeamState", "FIRING")
	Network.SetLocal("BeamHeat", 0.85)
	Network.SetLocal("BeamFuel", 0.4)
	task.delay(2.5, function()
		if Network._destroyed or version ~= Network._mockBeamVersion then return end
		Network.SetLocal("BeamState", "COOLING")
		Network.SetLocal("BeamHeat", 0.3)
	end)
	task.delay(5, function()
		if Network._destroyed or version ~= Network._mockBeamVersion then return end
		Network.SetLocal("BeamState", "READY")
		Network.SetLocal("BeamHeat", 0)
		Network.SetLocal("BeamFuel", 1)
	end)
end

function Network.MockTriggerCooldown(ability: string)
	if not Network.IsPreview then return end
	local ab = Network._state.MonsterAbilities[ability]
	if not ab then return end
	Network._mockCooldowns[ability] = os.clock() + ab.CooldownMax
	local copy = table.clone(Network._state.MonsterAbilities)
	copy[ability] = {Cooldown = ab.CooldownMax, CooldownMax = ab.CooldownMax, Ready = false}
	Network.SetLocal("MonsterAbilities", copy)
end

function Network.MockEndRound(winner: string)
	if not Network.IsPreview then return end
	Network.SetLocal("RoundPhase", "ENDED")
	Network.SetLocal("RoundWinner", winner)
	Network.SetLocal("RoundResults", {
		Winner = winner,
		Reason = if winner == "MONSTER" then "City 55% destroyed" else "Runners survived",
		MVP = "Kenji",
		TopCoinCollector = "Aiko",
		LongestSurvivor = "Kenji",
		CityDestruction = Network._state.CityDestruction,
		CoinsCollected = Network._state.RunnerCoins,
		WinBonus = 500,
		SurvivalBonus = 200,
		XP = 120,
		TotalRewards = 820,
		NextRoundIn = 15,
	})
end

--// LIFECYCLE -------------------------------------------------------------

function Network.Destroy()
	if Network._destroyed then return end
	Network._destroyed = true
	for _, conn in ipairs(Network._connections) do
		pcall(function()
			(conn :: any):Disconnect()
		end)
	end
	table.clear(Network._connections)
	for _, event in pairs(Network._listeners) do event:Destroy() end
	table.clear(Network._listeners)
end

return Network
