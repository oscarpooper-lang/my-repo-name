--!strict
--[[
	RUN FROM MONSTERS UI — Core/UIStore.luau
	Decoupled reactive state store with structural slice diffing.
	Every remote snapshot funnels into UIStore.DiffPatch so RunnerHUD, MonsterHUD,
	and SharedHUD only redraw the exact slice that changed.
]]

export type AbilitySlotState = {
	Id: string,
	Name: string,
	Key: string,
	Icon: string,
	Accent: Color3?,
	Cooldown: number,
	CooldownMax: number,
	Ready: boolean,
}

export type UIState = {
	PlayerRole: string,
	RoundPhase: string,
	RoundTimeRemaining: number,
	RoundTimeTotal: number,
	CityDestruction: number,
	CityDestructionMax: number,
	RunnerCoins: number,
	RunnerCoinsMax: number,
	AliveRunnerCount: number,

	PlayerHealth: number,
	PlayerHealthMax: number,
	PlayerStamina: number,
	PlayerStaminaMax: number,
	MovementState: string,
	MovementSpeed: number,
	FlowMomentum: number,
	DashCooldown: number,
	PunchCharge: number,
	PunchState: string,

	MonsterName: string,
	MonsterAbilities: { AbilitySlotState },
	BeamMode: string,
	BeamState: string,
	BeamHeat: number,
	BeamFuel: number,
	MonsterRampage: number,
	RadarPositions: { Vector2 },

	MonsterChance: number,
	CurrencyBalance: number,
	Wins: number,
	PremiumBalance: number,
	MonsterProximity: number,
	MonsterDistance: number,

	InputMode: string,
	LoadingProgress: number,
	LoadingStatus: string,

	SpectatorTarget: string?,
	SpectatorMode: string,
	SpectatorTelemetry: { [string]: any }?,
	RoundWinner: string?,
	RoundResults: { [string]: any }?,

	ShopCatalog: { any },
	LockerItems: { any },
	Quests: { any },
	Leaderboard: { any },
	Settings: { [string]: any },
	InputBindings: { [string]: string },
}

local UIStore = {}

local _state: { [string]: any } = {
	PlayerRole = "LOBBY",
	RoundPhase = "INTERMISSION",
	RoundTimeRemaining = 30,
	RoundTimeTotal = 30,
	CityDestruction = 0,
	CityDestructionMax = 55,
	RunnerCoins = 0,
	RunnerCoinsMax = 25,
	AliveRunnerCount = 6,

	PlayerHealth = 100,
	PlayerHealthMax = 100,
	PlayerStamina = 100,
	PlayerStaminaMax = 100,
	MovementState = "IDLE",
	MovementSpeed = 0,
	FlowMomentum = 0,
	DashCooldown = 1,
	PunchCharge = 0,
	PunchState = "IDLE",

	MonsterName = "GODZILLA",
	MonsterAbilities = {
		{ Id = "BREATH", Name = "BREATH", Key = "LMB", Icon = "Beam",        Cooldown = 0, CooldownMax = 8.0,  Ready = true },
		{ Id = "MODE",   Name = "MODE",   Key = "R",   Icon = "Radiation",   Cooldown = 0, CooldownMax = 1.0,  Ready = true },
		{ Id = "CLAW",   Name = "CLAW",   Key = "2",   Icon = "Claw",        Cooldown = 0, CooldownMax = 1.2,  Ready = true },
		{ Id = "TAIL",   Name = "TAIL",   Key = "3",   Icon = "TailWhip",    Cooldown = 0, CooldownMax = 3.0,  Ready = true },
		{ Id = "STOMP",  Name = "STOMP",  Key = "4",   Icon = "GroundStomp", Cooldown = 0, CooldownMax = 5.0,  Ready = true },
		{ Id = "ROAR",   Name = "ROAR",   Key = "5",   Icon = "KaijuRoar",   Cooldown = 0, CooldownMax = 10.0, Ready = true },
		{ Id = "POSE",   Name = "POSE",   Key = "6",   Icon = "KaijuPose",   Cooldown = 0, CooldownMax = 12.0, Ready = true },
	},
	BeamMode = "ATOMIC",
	BeamState = "READY",
	BeamHeat = 0,
	BeamFuel = 1,
	MonsterRampage = 0,
	RadarPositions = {},

	MonsterChance = 24,
	CurrencyBalance = 1250,
	Wins = 7,
	PremiumBalance = 0,
	MonsterProximity = 0,
	MonsterDistance = 999,

	InputMode = "KeyboardMouse",
	LoadingProgress = 0,
	LoadingStatus = "Initializing Tokyo skyline…",

	SpectatorTarget = nil,
	SpectatorMode = "FOLLOW",
	SpectatorTelemetry = nil,
	RoundWinner = nil,
	RoundResults = nil,

	ShopCatalog = {},
	LockerItems = {},
	Quests = {},
	Leaderboard = {},
	-- Live transaction ledger mirror (GameBridge.invokeTracked), keyed by
	-- idempotency key: "PURCHASE/<id>", "EQUIP/<cat>/<id>", "CLAIM/<id>".
	-- Entries carry Status ("PENDING"/"RESOLVED"), Success, Message,
	-- ElapsedMs, StartedAt and the request Payload. Preview-mode calls
	-- resolve synchronously and never touch this key.
	PendingRequests = {},
	Settings = {
		MasterVolume = 0.8,
		SFXVolume = 0.9,
		MusicVolume = 0.6,
		LowDebrisMode = false,
		AnimeOutlines = true,
		VFXQuality = true,
		ScreenShake = "HIGH",
		ShiftLockDefault = false,
		HideParkourHUD = false,
		ShowControlsHints = true,
		PerspectiveHUD = true,
		DistortionFX = true,
		MotionBlurDOF = true,
		ParallaxTilt = true,
	},
	InputBindings = {
		BREATH = "MouseButton1",
		MODE = "R",
		CLAW = "Two",
		TAIL = "Three",
		STOMP = "Four",
		ROAR = "Five",
		POSE = "Six",
		PUNCH = "MouseButton1",
		DASH = "LeftShift",
		SLIDE = "C",
	},
}

local _listeners: { [string]: { [any]: (newValue: any, oldValue: any) -> () } } = {}
local _eventListeners: { [string]: { [any]: (payload: any) -> () } } = {}

-- Bounded structural equality (prevents redundant HUD redraws on identical snapshots)
function UIStore.DeepEqual(a: any, b: any, depth: number?): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	local d = depth or 0
	if d >= 4 then
		return false
	end
	-- Fast path: sequence-likes (ability lists, catalogs, radar points) reject
	-- on length alone. A length mismatch can never hide a real diff in the
	-- other direction — equality still falls through to the full compare.
	if #a ~= #b then
		return false
	end
	for k, va in pairs(a) do
		if not UIStore.DeepEqual(va, b[k], d + 1) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

function UIStore.Get(key: string): any
	return _state[key]
end

function UIStore.GetAll(): { [string]: any }
	return _state
end

function UIStore.Set(key: string, value: any): boolean
	local old = _state[key]
	if UIStore.DeepEqual(old, value, 0) then
		return false
	end
	_state[key] = value
	local bucket = _listeners[key]
	if bucket then
		for _, fn in pairs(bucket) do
			task.spawn(fn, value, old)
		end
	end
	return true
end

function UIStore.Patch(patch: { [string]: any }): { string }
	local changed: { string } = {}
	for k, v in pairs(patch) do
		if UIStore.Set(k, v) then
			table.insert(changed, k)
		end
	end
	return changed
end

-- Alias for explicit diff-driven network snapshot ingestion
function UIStore.DiffPatch(snapshot: { [string]: any }): { string }
	return UIStore.Patch(snapshot)
end

function UIStore.OnChange(key: string, fn: (newValue: any, oldValue: any) -> (), fireImmediately: boolean?): { Disconnect: () -> () }
	local bucket = _listeners[key]
	if not bucket then
		bucket = {}
		_listeners[key] = bucket
	end
	local token = newproxy(false)
	bucket[token] = fn
	if fireImmediately then
		task.spawn(fn, _state[key], nil)
	end
	return {
		Disconnect = function()
			if _listeners[key] then
				_listeners[key][token] = nil
			end
		end,
	}
end

function UIStore.OnSliceChange(keys: { string }, fn: (changedKey: string, newValue: any) -> ()): { Disconnect: () -> () }
	local subs: { { Disconnect: () -> () } } = {}
	for _, k in ipairs(keys) do
		table.insert(subs, UIStore.OnChange(k, function(nv)
			fn(k, nv)
		end))
	end
	return {
		Disconnect = function()
			for _, s in ipairs(subs) do
				s:Disconnect()
			end
			table.clear(subs)
		end,
	}
end

function UIStore.EmitEvent(eventName: string, payload: any)
	local bucket = _eventListeners[eventName]
	if bucket then
		for _, fn in pairs(bucket) do
			task.spawn(fn, payload)
		end
	end
end

function UIStore.OnEvent(eventName: string, fn: (payload: any) -> ()): { Disconnect: () -> () }
	local bucket = _eventListeners[eventName]
	if not bucket then
		bucket = {}
		_eventListeners[eventName] = bucket
	end
	local token = newproxy(false)
	bucket[token] = fn
	return {
		Disconnect = function()
			if _eventListeners[eventName] then
				_eventListeners[eventName][token] = nil
			end
		end,
	}
end

function UIStore.ClearAll()
	table.clear(_listeners)
	table.clear(_eventListeners)
end

return UIStore
