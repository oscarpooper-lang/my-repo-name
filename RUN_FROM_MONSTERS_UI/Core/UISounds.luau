--!strict
--[[
	RUN FROM MONSTERS UI — Core/UISounds.luau
	Pooled, pitch-jittered SoundGroup audio engine with:
	  - Voice-pooled Sound instances (zero per-click Instance.new GC churn)
	  - Configurable pitch jitter per cue so rapid clicks & coins feel organic
	  - Hover debounce (55ms) to prevent ear-fatiguing grid sweeps
	  - Dynamic Danger-Muffle EqualizerSoundEffect driven by MonsterProximity
	  - SettingsController volume wiring (MasterVolume * SFXVolume)
]]

local SoundService = game:GetService("SoundService")

export type SoundSpec = {
	Id: string,
	Volume: number,
	Pitch: number,
	Jitter: number,
	PoolSize: number,
}

local UISounds = {}

UISounds.Ids = {
	Hover     = "",
	Click     = "",
	Open      = "",
	Close     = "",
	Coin      = "",
	Buy       = "",
	Error     = "",
	Hit       = "",
	ReadySlam = "",
	RoleSlam  = "",
	Heartbeat = "",
	Shutter   = "",
	Tick      = "",
	Victory   = "",
}

local SPECS: { [string]: SoundSpec } = {
	Hover     = { Id = "", Volume = 0.28, Pitch = 1.05, Jitter = 0.05, PoolSize = 3 },
	Click     = { Id = "", Volume = 0.45, Pitch = 1.00, Jitter = 0.06, PoolSize = 4 },
	Open      = { Id = "", Volume = 0.48, Pitch = 1.00, Jitter = 0.03, PoolSize = 2 },
	Close     = { Id = "", Volume = 0.42, Pitch = 0.92, Jitter = 0.03, PoolSize = 2 },
	Coin      = { Id = "", Volume = 0.55, Pitch = 1.10, Jitter = 0.08, PoolSize = 5 },
	Buy       = { Id = "", Volume = 0.62, Pitch = 1.00, Jitter = 0.03, PoolSize = 2 },
	Error     = { Id = "", Volume = 0.55, Pitch = 0.90, Jitter = 0.02, PoolSize = 2 },
	Hit       = { Id = "", Volume = 0.72, Pitch = 0.96, Jitter = 0.08, PoolSize = 3 },
	ReadySlam = { Id = "", Volume = 0.68, Pitch = 1.02, Jitter = 0.04, PoolSize = 3 },
	RoleSlam  = { Id = "", Volume = 0.85, Pitch = 0.94, Jitter = 0.02, PoolSize = 2 },
	Heartbeat = { Id = "", Volume = 0.65, Pitch = 1.00, Jitter = 0.03, PoolSize = 2 },
	Shutter   = { Id = "", Volume = 0.52, Pitch = 1.00, Jitter = 0.03, PoolSize = 2 },
	Tick      = { Id = "", Volume = 0.30, Pitch = 1.15, Jitter = 0.04, PoolSize = 4 },
	Victory   = { Id = "", Volume = 0.75, Pitch = 1.00, Jitter = 0.00, PoolSize = 2 },
}

local HOVER_DEBOUNCE_SEC = 0.055
local _pools: { [string]: { Sound } } = {}
local _cursors: { [string]: number } = {}
local _lastPlayTime: { [string]: number } = {}
local _masterGain = 0.72
local _dangerIntensity = 0
local _uiGroup: SoundGroup? = nil
local _muffleEQ: EqualizerSoundEffect? = nil
local _rng = Random.new()

local function ensureGroup(): SoundGroup
	if _uiGroup and _uiGroup.Parent then
		return _uiGroup
	end
	local existing = SoundService:FindFirstChild("SFX")
	if existing and existing:IsA("SoundGroup") then
		_uiGroup = existing
	else
		local g = Instance.new("SoundGroup")
		g.Name = "SFX"
		g.Volume = _masterGain
		g.Parent = SoundService
		_uiGroup = g
	end
	local eq = (_uiGroup :: SoundGroup):FindFirstChild("RFM_DangerMuffle")
	if eq and eq:IsA("EqualizerSoundEffect") then
		_muffleEQ = eq
	else
		local created = Instance.new("EqualizerSoundEffect")
		created.Name = "RFM_DangerMuffle"
		created.LowGain = 0
		created.MidGain = 0
		created.HighGain = 0
		created.Enabled = false
		created.Parent = _uiGroup
		_muffleEQ = created
	end
	return _uiGroup :: SoundGroup
end

local function getPooledSound(name: string, id: string, spec: SoundSpec): Sound
	local group = ensureGroup()
	local pool = _pools[name]
	if not pool then
		pool = {}
		_pools[name] = pool
		_cursors[name] = 0
	end
	local size = math.max(1, spec.PoolSize)
	local cursor = ((_cursors[name] or 0) % size) + 1
	_cursors[name] = cursor

	local sound = pool[cursor]
	if not sound or not sound.Parent then
		sound = Instance.new("Sound")
		sound.Name = "UI_" .. name .. "_" .. tostring(cursor)
		sound.SoundGroup = group
		sound.RollOffMaxDistance = 0
		sound.Parent = group
		pool[cursor] = sound
	end
	if sound.SoundId ~= id then
		sound.SoundId = id
	end
	return sound
end

function UISounds.SetVolume(master: number, sfx: number)
	_masterGain = math.clamp(master, 0, 1) * math.clamp(sfx, 0, 1)
	local g = ensureGroup()
	g.Volume = _masterGain
end

function UISounds.SetDangerMuffle(proximity01: number)
	local alpha = math.clamp(proximity01, 0, 1)
	if math.abs(alpha - _dangerIntensity) < 0.01 then
		return
	end
	_dangerIntensity = alpha
	ensureGroup()
	local eq = _muffleEQ
	if not eq then return end
	eq.Enabled = alpha > 0.08
	eq.HighGain = -18 * alpha
	eq.MidGain = -6 * alpha
	eq.LowGain = 5 * alpha
end

function UISounds.Play(name: string, pitchOverride: number?, volumeOverride: number?)
	local id = (UISounds.Ids :: any)[name]
	if type(id) ~= "string" or id == "" then
		return
	end
	local now = os.clock()
	if name == "Hover" then
		local prev = _lastPlayTime[name] or 0
		if (now - prev) < HOVER_DEBOUNCE_SEC then
			return
		end
	end
	_lastPlayTime[name] = now

	local spec = SPECS[name] or { Id = id, Volume = 0.5, Pitch = 1, Jitter = 0.04, PoolSize = 3 }
	local sound = getPooledSound(name, id, spec)
	local jitter = if spec.Jitter > 0 then _rng:NextNumber(-spec.Jitter, spec.Jitter) else 0
	sound.Volume = math.clamp(volumeOverride or spec.Volume, 0, 2)
	sound.PlaybackSpeed = math.max(0.25, (pitchOverride or spec.Pitch) + jitter)
	sound.TimePosition = 0
	sound:Play()
end

function UISounds.Destroy()
	for _, pool in pairs(_pools) do
		for _, s in ipairs(pool) do
			if s.Parent then
				s:Stop()
				s:Destroy()
			end
		end
	end
	table.clear(_pools)
	table.clear(_cursors)
	table.clear(_lastPlayTime)
	if _muffleEQ and _muffleEQ.Parent then
		_muffleEQ.Enabled = false
	end
end

return UISounds
