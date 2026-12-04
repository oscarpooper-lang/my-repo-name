--!strict
--[[
	RUN FROM MONSTERS UI — Core/GameFeel.luau
	Central game-feel director: every cross-cutting gameplay event plays ONE
	layered cinematic reaction (sound + optical distortion + rig impulse +
	debris burst) instead of each view improvising its own.

	OWNERSHIP SPLIT (no doubles by construction):
	  - GameFeel owns GLOBAL screen layers: UISounds, DistortionFX pulses,
	    PerspectiveRig impulses, fullscreen Juice bursts.
	  - Views own LOCAL element animation: toasts, meters, crest shake,
	    RoleReveal/Results cinematic sequences, modal open/close ceremony.

	Intensity is authored at MAX and scaled DOWN by player settings:
	  - ScreenShake OFF/LOW/MED/HIGH scales rig impulses (OFF = no motion).
	  - Settings.DistortionFX = false skips chroma/glitch/shockwave layers.
	  - Settings.LowDebrisMode = true skips bursts and shockwave rings.
	Per-effect cooldowns keep machine-gun events (coins, city ticks) from
	turning into mud: a cooling effect plays nothing until its gap expires.
]]

local UITheme = require(script.Parent:WaitForChild("UITheme"))
local UIStore = require(script.Parent:WaitForChild("UIStore"))
local UISounds = require(script.Parent:WaitForChild("UISounds"))
local Juice = require(script.Parent:WaitForChild("Juice"))
local DistortionFX = require(script.Parent:WaitForChild("DistortionFX"))
local PerspectiveRig = require(script.Parent:WaitForChild("PerspectiveRig"))
local SafeZone = require(script.Parent:WaitForChild("SafeZone"))
local Trove = require(script.Parent:WaitForChild("Trove"))

local GameFeel = {}

local _initialized = false
local _trove: any = nil
local _layer: ScreenGui? = nil
local _root: Frame? = nil

-- Last execution time per effect tag (os.clock). Powers cooldowns and the
-- GetLastPlayed introspection used by tests and debug tooling.
local _lastPlay: { [string]: number } = {}

-- Roar fires once per rampage fill: armed until 0.98, re-armed below 0.5.
local _roarArmed = true

local function getSettings(): any
	local s = UIStore.Get("Settings")
	if type(s) == "table" then
		return s
	end
	return {}
end

-- Rig-motion scale. Missing/unknown settings default to MAX.
local function shakeScale(): number
	local mode = getSettings().ScreenShake
	if mode == "OFF" then
		return 0
	elseif mode == "LOW" then
		return 0.45
	elseif mode == "MED" then
		return 0.72
	end
	return 1.0
end

local function distortionOn(): boolean
	return getSettings().DistortionFX ~= false
end

local function debrisOn(): boolean
	return getSettings().LowDebrisMode ~= true
end

-- Cooldown gate: returns true and stamps the tag when the effect may play.
local function canPlay(tag: string, gapSec: number): boolean
	local now = os.clock()
	local last = _lastPlay[tag]
	if last and (now - last) < gapSec then
		return false
	end
	_lastPlay[tag] = now
	return true
end

--// SETTINGS-GATED LAYER PRIMITIVES ------------------------------------------

local function impulse(px: number, py: number, pz: number, rx: number, ry: number, rz: number)
	local s = shakeScale()
	if s <= 0 then
		return
	end
	PerspectiveRig.AddImpulse(
		Vector3.new(px * s, py * s, pz * s),
		Vector3.new(rx * s, ry * s, rz * s)
	)
end

local function chroma(intensity: number, duration: number)
	if distortionOn() then
		DistortionFX.ChromaticPulse(intensity, duration)
	end
end

local function glitch(intensity: number, duration: number, tint: Color3?)
	if distortionOn() then
		DistortionFX.GlitchBurst(intensity, duration, tint)
	end
end

local function shockwave(origin: Vector2, color: Color3, strength: number)
	if distortionOn() and debrisOn() then
		DistortionFX.Shockwave(origin, color, strength)
	end
end

local function burst(origin: UDim2, colors: { Color3 }, count: number)
	if debrisOn() and _root and _root.Parent then
		Juice.Burst(_root, origin, colors, count)
	end
end

--// EVENT RECIPES (authored at MAX intensity) --------------------------------

local function onCoin(_payload: any)
	if not canPlay("coin", 0.2) then
		return
	end
	UISounds.Play("Coin", 1.1)
	burst(UDim2.new(0.5, 0, 0, 82), { UITheme.Colors.Gold, UITheme.Colors.RunnerCyan, Color3.new(1, 1, 1) }, 12)
	chroma(0.3, 0.22)
	impulse(0, 0.03, 0.04, -1.5, 0, 0)
end

local function onDamage(_payload: any)
	if not canPlay("damage", 0.35) then
		return
	end
	UISounds.Play("Hit")
	chroma(0.82, 0.32)
	glitch(0.5, 0.25, UITheme.Colors.MonsterCrimson)
	impulse(0, -0.05, -0.12, 4, -3, 5)
end

local function onKill(payload: any)
	if not canPlay("kill", 0.5) then
		return
	end
	local kind = if type(payload) == "table" then tostring(payload.Kind or "") else ""
	if kind == "CITY" then
		UISounds.Play("Hit", 0.8, 1)
		shockwave(Vector2.new(0.5, 0.55), UITheme.Colors.WarningAmber, 1.35)
		chroma(0.55, 0.3)
		impulse(0, -0.04, -0.1, 3, -2, 4)
	else
		UISounds.Play("Hit", 0.9, 1)
		shockwave(Vector2.new(0.5, 0.5), UITheme.Colors.MonsterCrimson, 1.2)
		glitch(0.55, 0.3, UITheme.Colors.MonsterCrimson)
		chroma(0.5, 0.28)
		impulse(0, -0.04, -0.1, 3, -2, 4)
	end
end

local function onQuest(_payload: any)
	if not canPlay("quest", 0.3) then
		return
	end
	UISounds.Play("Coin", 1.25)
	burst(UDim2.fromScale(0.5, 0.3), { UITheme.Colors.Gold, Color3.new(1, 1, 1), UITheme.Colors.SuccessGreen }, 14)
	chroma(0.42, 0.26)
	impulse(0, 0.02, 0.03, -1, 0, 0)
end

local function onPurchase(_payload: any)
	if not canPlay("purchase", 0.3) then
		return
	end
	UISounds.Play("Buy")
	chroma(0.35, 0.22)
	impulse(0, 0.015, 0.03, -1, 0, 1)
end

local function onEquip(_payload: any)
	if not canPlay("equip", 0.3) then
		return
	end
	UISounds.Play("ReadySlam")
	chroma(0.32, 0.2)
	impulse(0, -0.015, 0.03, 1, 0, -1)
end

local function resetAmbientFX()
	-- HUD loops stop writing warp/haze targets the moment their guis disable;
	-- without this reset the last values would freeze over lobby/results.
	DistortionFX.SetSpeedWarp(0)
	DistortionFX.SetHeatHaze(0)
end

local function onPhase(phase: any)
	local p = tostring(phase or "")
	if p == "ENDED" then
		if not canPlay("phase_end", 2) then
			return
		end
		local r = UIStore.Get("RoundResults")
		local winner = if type(r) == "table" then tostring(r.Winner or "") else ""
		if winner == "RUNNERS" then
			shockwave(Vector2.new(0.5, 0.46), UITheme.Colors.Gold, 1.6)
			chroma(0.7, 0.4)
			impulse(0, -0.03, -0.15, 2, 0, 3)
		else
			shockwave(Vector2.new(0.5, 0.46), UITheme.Colors.MonsterCrimson, 1.5)
			glitch(0.7, 0.4, UITheme.Colors.MonsterCrimson)
			chroma(0.6, 0.35)
			impulse(0, -0.06, -0.18, 5, -3, 6)
		end
		resetAmbientFX()
	elseif p == "INTERMISSION" or p == "WAITING" then
		_lastPlay["lobby_reset"] = os.clock()
		resetAmbientFX()
	elseif p == "DEPLOYING" then
		if not canPlay("phase_deploy", 2) then
			return
		end
		glitch(0.45, 0.3, UITheme.Colors.RunnerCyan)
	end
	-- ACTIVE is owned by RoleRevealView's cinematic; GameFeel stays out.
end

local function onRampage(value: any)
	local v = tonumber(value) or 0
	if v >= 0.98 and _roarArmed then
		_roarArmed = false
		_lastPlay["roar"] = os.clock()
		UISounds.Play("RoleSlam")
		glitch(0.85, 0.45, UITheme.Colors.MonsterCrimson)
		chroma(0.6, 0.35)
		impulse(0, -0.08, -0.2, 6, -4, 7)
	elseif v < 0.5 then
		_roarArmed = true
	end
end

--// LIFECYCLE -----------------------------------------------------------------

function GameFeel.Init(playerGui: Instance)
	if _initialized then
		return
	end
	_initialized = true
	_trove = Trove.New()

	local gui, root = SafeZone.CreateGui(playerGui, "RFM_GameFeel", 80, "Overlay")
	gui.IgnoreGuiInset = true
	_layer = gui
	_root = root
	_trove:Add(gui)

	_trove:Add(UIStore.OnEvent("CoinCollected", onCoin))
	_trove:Add(UIStore.OnEvent("DamageTaken", onDamage))
	_trove:Add(UIStore.OnEvent("KillFeed", onKill))
	_trove:Add(UIStore.OnEvent("QuestClaimed", onQuest))
	_trove:Add(UIStore.OnEvent("PurchaseMade", onPurchase))
	_trove:Add(UIStore.OnEvent("ItemEquipped", onEquip))
	_trove:Add(UIStore.OnChange("RoundPhase", onPhase))
	_trove:Add(UIStore.OnChange("MonsterRampage", onRampage))
end

function GameFeel.Destroy()
	if not _initialized then
		return
	end
	_initialized = false
	if _trove then
		_trove:Destroy()
		_trove = nil
	end
	_layer = nil
	_root = nil
	table.clear(_lastPlay)
	_roarArmed = true
end

-- Introspection for tests/debug: when did `tag` last execute (os.clock), if ever.
function GameFeel.GetLastPlayed(tag: string): number?
	return _lastPlay[tag]
end

return GameFeel
