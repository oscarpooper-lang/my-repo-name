--!strict
--[[
	RUN FROM MONSTERS UI — Core/DistortionFX.luau
	AAA Optical Distortion, Chromatic Aberration, Glitch Tear, Speed-Warp & Camera Lens Engine.

	Capabilities (100% procedural Roblox native, zero external image assets required):
	  - DistortionFX.ChromaticPulse(intensity, duration)
	      Splits RGB optical edge fringes + all registered chromatic text ghosts with spring decay.
	  - DistortionFX.AttachChromaticText(label, maxSplitPx)
	      Binds Cyan (#00F0FF) & Crimson (#FF1E56) RGB ghost channels behind hero display labels.
	  - DistortionFX.Shockwave(originScale, color, strength)
	      Multi-ring chromatic lens refraction wave + camera FOV punch + micro-blur impulse.
	  - DistortionFX.GlitchBurst(intensity, duration, tint)
	      Horizontal slice scanline tear bars with rapid chromatic offset jitter.
	  - DistortionFX.SetSpeedWarp(alpha, color)
	      16 radial perspective-converging kinetic speed streaks around viewport periphery.
	  - DistortionFX.SetHeatHaze(alpha, color)
	      Counter-scrolling radiation/heat shimmer bands for Kaiju proximity or Atomic Beam heat.
	  - DistortionFX.SetModalDOF(active)
	      Smooth Depth-of-Field backdrop blur when Shop, Locker, or Settings modals open.
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local UIStore = require(script.Parent:WaitForChild("UIStore"))
local SafeZone = require(script.Parent:WaitForChild("SafeZone"))

export type ChromaticTextHandle = {
	SyncText: (self: ChromaticTextHandle, text: string?) -> (),
	SetIntensity: (self: ChromaticTextHandle, px: number) -> (),
	Destroy: (self: ChromaticTextHandle) -> (),
}

type GhostEntry = {
	Source: TextLabel,
	CyanGhost: TextLabel,
	RedGhost: TextLabel,
	MaxSplitPx: number,
	BaseSplitPx: number,
	LastSplitPx: number,
	LastBaseP: UDim2?,
	Conn: RBXScriptConnection?,
}

local DistortionFX = {}

local CYAN_FRINGE = Color3.fromHex("#00F0FF")
local RED_FRINGE = Color3.fromHex("#FF1E56")
local WHITE = Color3.new(1, 1, 1)

local _initialized = false
local _gui: ScreenGui? = nil
local _root: Frame? = nil
local _renderConn: RBXScriptConnection? = nil
local _unsubs: { { Disconnect: () -> () } } = {}

-- Optical edge chromatic rails
local _leftCyan: Frame? = nil
local _rightRed: Frame? = nil
local _topCyan: Frame? = nil
local _botRed: Frame? = nil

-- Radial speed-warp streaks (16 converging perspective lines)
local _warpContainer: Frame? = nil
local _warpStreaks: { { Frame: Frame, Angle: number, BaseDist: number, Phase: number } } = {}
local _warpAlpha = 0
local _warpTargetAlpha = 0
local _warpColor = CYAN_FRINGE

-- Heat-haze / radiation shimmer bands
local _hazeTop: Frame? = nil
local _hazeBot: Frame? = nil
local _hazeTopGrad: UIGradient? = nil
local _hazeBotGrad: UIGradient? = nil
local _hazeAlpha = 0
local _hazeTargetAlpha = 0

-- Glitch tear bars pool
local _glitchBars: { Frame } = {}
local _glitchRemaining = 0
local _glitchIntensity = 0
local _glitchTint = CYAN_FRINGE

-- Chromatic pulse state
local _chromaLevel = 0
local _chromaDecayRate = 2.8

-- Registered chromatic text ghosts
local _ghosts: { [any]: GhostEntry } = {}

-- Camera / Lighting post-processing effects
local _blurEffect: BlurEffect? = nil
local _colorEffect: ColorCorrectionEffect? = nil
local _modalDofCount = 0
local _impactBlur = 0
local _fovBase: number? = nil
local _fovPunch = 0

local function isDistortionEnabled(): boolean
	local s = UIStore.Get("Settings")
	if type(s) == "table" and s.DistortionFX == false then
		return false
	end
	return true
end

local function isDofEnabled(): boolean
	local s = UIStore.Get("Settings")
	if type(s) == "table" and s.MotionBlurDOF == false then
		return false
	end
	return true
end

local function makeEdgeRail(name: string, size: UDim2, pos: UDim2, anchor: Vector2, color: Color3, rot: number, parent: Instance): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.AnchorPoint = anchor
	f.BackgroundColor3 = color
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = 2
	f.Parent = parent

	local g = Instance.new("UIGradient")
	g.Rotation = rot
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	g.Parent = f
	return f
end

local function buildOverlay(playerGui: Instance)
	local gui, root = SafeZone.CreateGui(playerGui, "RFM_DistortionFX", 85, "Overlay")
	gui.IgnoreGuiInset = true
	_gui = gui
	_root = root

	-- 1. Peripheral Chromatic Aberration Edge Fringes (Cyan left/top, Crimson right/bottom)
	_leftCyan = makeEdgeRail("ChromaLeftCyan", UDim2.new(0, 26, 1, 0), UDim2.fromScale(0, 0), Vector2.new(0, 0), CYAN_FRINGE, 0, root)
	_rightRed = makeEdgeRail("ChromaRightRed", UDim2.new(0, 26, 1, 0), UDim2.fromScale(1, 0), Vector2.new(1, 0), RED_FRINGE, 180, root)
	_topCyan  = makeEdgeRail("ChromaTopCyan",  UDim2.new(1, 0, 0, 18), UDim2.fromScale(0, 0), Vector2.new(0, 0), CYAN_FRINGE, 90, root)
	_botRed   = makeEdgeRail("ChromaBotRed",   UDim2.new(1, 0, 0, 18), UDim2.fromScale(0, 1), Vector2.new(0, 1), RED_FRINGE, 270, root)

	-- 2. 16 Radial Perspective Speed-Warp Streaks
	local warpHolder = Instance.new("Frame")
	warpHolder.Name = "SpeedWarpLayer"
	warpHolder.Size = UDim2.fromScale(1, 1)
	warpHolder.BackgroundTransparency = 1
	warpHolder.ClipsDescendants = true
	warpHolder.ZIndex = 1
	warpHolder.Parent = root
	_warpContainer = warpHolder

	table.clear(_warpStreaks)
	local count = 16
	for i = 1, count do
		local angle = ((i - 1) / count) * math.pi * 2
		local streak = Instance.new("Frame")
		streak.Name = "WarpStreak_" .. tostring(i)
		streak.AnchorPoint = Vector2.new(0.5, 0.5)
		streak.Size = UDim2.fromOffset(140, 2)
		streak.BackgroundColor3 = CYAN_FRINGE
		streak.BackgroundTransparency = 1
		streak.BorderSizePixel = 0
		streak.Rotation = math.deg(angle)
		streak.Parent = warpHolder

		local grad = Instance.new("UIGradient")
		grad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.55, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		grad.Parent = streak

		table.insert(_warpStreaks, {
			Frame = streak,
			Angle = angle,
			BaseDist = 0.44 + (i % 3) * 0.04,
			Phase = i * 1.37,
		})
	end

	-- 3. Heat-Haze / Radiation Shimmer Bands
	local function makeHaze(name: string, pos: UDim2, anchor: Vector2): (Frame, UIGradient)
		local f = Instance.new("Frame")
		f.Name = name
		f.Size = UDim2.new(1, 0, 0, 46)
		f.Position = pos
		f.AnchorPoint = anchor
		f.BackgroundColor3 = Color3.fromHex("#FF6B35")
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.ZIndex = 3
		f.Parent = root

		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0.45),
			NumberSequenceKeypoint.new(0.5, 0.9),
			NumberSequenceKeypoint.new(0.75, 0.4),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = f
		return f, g
	end
	_hazeTop, _hazeTopGrad = makeHaze("HeatHazeTop", UDim2.fromScale(0, 0), Vector2.new(0, 0))
	_hazeBot, _hazeBotGrad = makeHaze("HeatHazeBot", UDim2.fromScale(0, 1), Vector2.new(0, 1))

	-- 4. Glitch Tear Bar Pool (8 horizontal optical displacement slices)
	table.clear(_glitchBars)
	for i = 1, 8 do
		local bar = Instance.new("Frame")
		bar.Name = "GlitchBar_" .. tostring(i)
		bar.Size = UDim2.new(1, 0, 0, 6)
		bar.Position = UDim2.fromScale(0, (i - 0.5) / 8)
		bar.BackgroundColor3 = if i % 2 == 0 then CYAN_FRINGE else RED_FRINGE
		bar.BackgroundTransparency = 1
		bar.BorderSizePixel = 0
		bar.Visible = false
		bar.ZIndex = 8
		bar.Parent = root
		table.insert(_glitchBars, bar)
	end
end

local function ensurePostEffects()
	pcall(function()
		if not _blurEffect or not _blurEffect.Parent then
			local b = Instance.new("BlurEffect")
			b.Name = "RFM_ModalAndImpactBlur"
			b.Size = 0
			b.Enabled = true
			b.Parent = Lighting
			_blurEffect = b
		end
		if not _colorEffect or not _colorEffect.Parent then
			local cc = Instance.new("ColorCorrectionEffect")
			cc.Name = "RFM_OpticalColorFX"
			cc.Contrast = 0
			cc.Saturation = 0
			cc.TintColor = WHITE
			cc.Enabled = true
			cc.Parent = Lighting
			_colorEffect = cc
		end
	end)
end

local function stepFX(dt: number)
	local clampedDt = math.min(dt, 1 / 20)
	local enabled = isDistortionEnabled()
	local now = os.clock()

	-- 1. Decay chromatic pulse
	if _chromaLevel > 0.001 then
		_chromaLevel = math.max(0, _chromaLevel - clampedDt * _chromaDecayRate)
	else
		_chromaLevel = 0
	end

	local effChroma = if enabled then _chromaLevel else 0
	local edgeTrans = 1 - math.clamp(effChroma * 0.55, 0, 0.65)
	local edgeW = math.floor(14 + effChroma * 38)
	if _leftCyan then
		_leftCyan.BackgroundTransparency = edgeTrans
		_leftCyan.Size = UDim2.new(0, edgeW, 1, 0)
	end
	if _rightRed then
		_rightRed.BackgroundTransparency = edgeTrans
		_rightRed.Size = UDim2.new(0, edgeW, 1, 0)
	end
	if _topCyan then _topCyan.BackgroundTransparency = math.min(1, edgeTrans + 0.12) end
	if _botRed then _botRed.BackgroundTransparency = math.min(1, edgeTrans + 0.12) end

	-- 2. Sync all registered Chromatic RGB Text Ghosts
	for token, entry in pairs(_ghosts) do
		if not entry.Source.Parent then
			if entry.Conn then entry.Conn:Disconnect() end
			_ghosts[token] = nil
		else
			local jitter = if effChroma > 0.05 then math.sin(now * 58) * effChroma * 2.5 else 0
			local splitPx = if enabled then (entry.BaseSplitPx + effChroma * entry.MaxSplitPx + math.abs(jitter)) else 0
			local vis = enabled and splitPx > 0.35 and entry.Source.Visible
			local baseP = if entry.CyanGhost.Parent == entry.Source then UDim2.fromOffset(0, 0) else entry.Source.Position
			local moved = entry.LastBaseP == nil or baseP ~= entry.LastBaseP
			if vis ~= entry.CyanGhost.Visible or (vis and (math.abs(splitPx - entry.LastSplitPx) > 0.02 or moved)) then
				entry.LastSplitPx = splitPx
				entry.LastBaseP = baseP
				entry.CyanGhost.Visible = vis
				entry.RedGhost.Visible = vis
				if vis then
					local alpha = math.clamp(0.42 + effChroma * 0.38, 0.22, 0.82)
					entry.CyanGhost.TextTransparency = 1 - alpha
					entry.RedGhost.TextTransparency = 1 - alpha
					entry.CyanGhost.Position = UDim2.new(baseP.X.Scale, baseP.X.Offset - splitPx, baseP.Y.Scale, baseP.Y.Offset - splitPx * 0.25)
					entry.RedGhost.Position = UDim2.new(baseP.X.Scale, baseP.X.Offset + splitPx, baseP.Y.Scale, baseP.Y.Offset + splitPx * 0.25)
				end
			end
		end
	end

	-- 3. Smooth Radial Speed-Warp Streaks
	local targetWarp = if enabled then _warpTargetAlpha else 0
	_warpAlpha += (targetWarp - _warpAlpha) * math.min(1, clampedDt * 9)
	if _warpContainer then
		_warpContainer.Visible = _warpAlpha > 0.02
		if _warpContainer.Visible then
			for _, st in ipairs(_warpStreaks) do
				local pulse = 0.72 + 0.28 * math.sin(now * 24 + st.Phase)
				local dist = st.BaseDist - _warpAlpha * 0.07 + math.sin(now * 19 + st.Phase) * 0.02
				local cx = 0.5 + math.cos(st.Angle) * dist
				local cy = 0.5 + math.sin(st.Angle) * dist
				st.Frame.Position = UDim2.fromScale(cx, cy)
				st.Frame.Size = UDim2.fromOffset(math.floor(90 + _warpAlpha * 165 * pulse), if _warpAlpha > 0.6 then 3 else 2)
				st.Frame.BackgroundColor3 = _warpColor
				st.Frame.BackgroundTransparency = 1 - math.clamp(_warpAlpha * 0.65 * pulse, 0, 0.78)
			end
		end
	end

	-- 4. Heat-Haze Shimmer (parked while settled: no invisible offset animation)
	local targetHaze = if enabled then _hazeTargetAlpha else 0
	_hazeAlpha += (targetHaze - _hazeAlpha) * math.min(1, clampedDt * 6)
	if targetHaze == 0 and _hazeAlpha < 0.004 then
		_hazeAlpha = 0
		if _hazeTop and _hazeTop.BackgroundTransparency ~= 1 then
			_hazeTop.BackgroundTransparency = 1
		end
		if _hazeBot and _hazeBot.BackgroundTransparency ~= 1 then
			_hazeBot.BackgroundTransparency = 1
		end
	else
		local hazeTrans = 1 - math.clamp(_hazeAlpha * 0.38, 0, 0.42)
		if _hazeTop and _hazeTopGrad then
			_hazeTop.BackgroundTransparency = hazeTrans
			_hazeTopGrad.Offset = Vector2.new(math.sin(now * 3.2) * 0.45, 0)
		end
		if _hazeBot and _hazeBotGrad then
			_hazeBot.BackgroundTransparency = hazeTrans
			_hazeBotGrad.Offset = Vector2.new(-math.sin(now * 2.8) * 0.45, 0)
		end
	end

	-- 5. Glitch Slice Tear Bars
	if _glitchRemaining > 0 and enabled then
		_glitchRemaining = math.max(0, _glitchRemaining - clampedDt)
		local fade = math.clamp(_glitchRemaining * 4, 0, 1) * _glitchIntensity
		for i, bar in ipairs(_glitchBars) do
			local activeBar = ((math.floor(now * 45) + i * 3) % 3 == 0)
			bar.Visible = activeBar and fade > 0.05
			if bar.Visible then
				local h = 2 + ((i * 7 + math.floor(now * 60)) % 14)
				local y = ((i * 0.13 + math.sin(now * 31 + i) * 0.18) % 0.92) + 0.04
				local xShift = math.sin(now * 90 + i * 5) * 42 * fade
				bar.Size = UDim2.new(0.4 + 0.55 * ((i % 3) / 2), 0, 0, h)
				bar.Position = UDim2.new(0.05 + (i % 2) * 0.12, xShift, y, 0)
				bar.BackgroundColor3 = if i % 3 == 0 then _glitchTint elseif i % 2 == 0 then CYAN_FRINGE else RED_FRINGE
				bar.BackgroundTransparency = 1 - math.clamp(fade * 0.55, 0, 0.65)
			end
		end
	else
		for _, bar in ipairs(_glitchBars) do
			if bar.Visible then bar.Visible = false end
		end
	end

	-- 6. Camera FOV Punch & Post-Processing Blur/Color
	if _impactBlur > 0.01 then
		_impactBlur = math.max(0, _impactBlur - clampedDt * 28)
	else
		_impactBlur = 0
	end
	if _blurEffect and _blurEffect.Parent then
		local targetBlur = if isDofEnabled() then ((if _modalDofCount > 0 then 11 else 0) + _impactBlur) else 0
		local nextSize = _blurEffect.Size + (targetBlur - _blurEffect.Size) * math.min(1, clampedDt * 12)
		if math.abs(nextSize - targetBlur) < 0.02 then
			nextSize = targetBlur
		end
		if nextSize ~= _blurEffect.Size then
			_blurEffect.Size = nextSize
		end
	end
	if _colorEffect and _colorEffect.Parent then
		local targetContrast = if enabled then (effChroma * 0.18) else 0
		local targetSat = if enabled then (effChroma * 0.22 + _warpAlpha * 0.12) else 0
		local nextContrast = _colorEffect.Contrast + (targetContrast - _colorEffect.Contrast) * math.min(1, clampedDt * 10)
		if math.abs(nextContrast - targetContrast) < 0.001 then
			nextContrast = targetContrast
		end
		if nextContrast ~= _colorEffect.Contrast then
			_colorEffect.Contrast = nextContrast
		end
		local nextSat = _colorEffect.Saturation + (targetSat - _colorEffect.Saturation) * math.min(1, clampedDt * 10)
		if math.abs(nextSat - targetSat) < 0.001 then
			nextSat = targetSat
		end
		if nextSat ~= _colorEffect.Saturation then
			_colorEffect.Saturation = nextSat
		end
	end

	if math.abs(_fovPunch) > 0.02 then
		local cam = workspace.CurrentCamera
		if cam then
			if _fovBase == nil then
				_fovBase = cam.FieldOfView
			end
			_fovPunch += (0 - _fovPunch) * math.min(1, clampedDt * 11)
			if isDofEnabled() then
				cam.FieldOfView = (_fovBase :: number) + _fovPunch
			end
		end
	elseif _fovBase ~= nil then
		local cam = workspace.CurrentCamera
		if cam and isDofEnabled() then
			cam.FieldOfView = _fovBase
		end
		_fovBase = nil
	end
end

function DistortionFX.Init(playerGui: Instance)
	if _initialized then
		return
	end
	_initialized = true
	buildOverlay(playerGui)
	ensurePostEffects()
	_renderConn = RunService.RenderStepped:Connect(stepFX)
end

function DistortionFX.ChromaticPulse(intensity: number?, duration: number?)
	if not isDistortionEnabled() then return end
	local lvl = math.clamp(intensity or 0.85, 0.1, 1.5)
	local dur = math.max(0.12, duration or 0.35)
	_chromaLevel = math.max(_chromaLevel, lvl)
	_chromaDecayRate = lvl / dur
end

function DistortionFX.GlitchBurst(intensity: number?, duration: number?, tint: Color3?)
	if not isDistortionEnabled() then return end
	_glitchIntensity = math.clamp(intensity or 0.8, 0.1, 1.2)
	_glitchRemaining = math.max(_glitchRemaining, duration or 0.26)
	_glitchTint = tint or CYAN_FRINGE
	DistortionFX.ChromaticPulse(_glitchIntensity * 0.9, (duration or 0.26) * 1.2)
end

function DistortionFX.Shockwave(originScale: Vector2?, color: Color3?, strength: number?)
	if not isDistortionEnabled() or not _root then return end
	local origin = originScale or Vector2.new(0.5, 0.5)
	local col = color or CYAN_FRINGE
	local str = math.clamp(strength or 1.0, 0.3, 1.6)

	local rings = {
		{ Color = CYAN_FRINGE, Delay = 0.00, Thick = 5 * str, TargetScale = 1.45 * str, Dur = 0.42 },
		{ Color = col,         Delay = 0.03, Thick = 8 * str, TargetScale = 1.25 * str, Dur = 0.36 },
		{ Color = RED_FRINGE,  Delay = 0.06, Thick = 4 * str, TargetScale = 1.55 * str, Dur = 0.46 },
	}

	for _, cfg in ipairs(rings) do
		task.delay(cfg.Delay, function()
			if not _root or not _root.Parent then return end
			local ring = Instance.new("Frame")
			ring.Name = "OpticalShockwave"
			ring.AnchorPoint = Vector2.new(0.5, 0.5)
			ring.Position = UDim2.fromScale(origin.X, origin.Y)
			ring.Size = UDim2.fromOffset(36, 36)
			ring.BackgroundTransparency = 1
			ring.ZIndex = 7
			ring.Parent = _root

			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(1, 0)
			corner.Parent = ring

			local stroke = Instance.new("UIStroke")
			stroke.Color = cfg.Color
			stroke.Thickness = cfg.Thick
			stroke.Transparency = 0.1
			stroke.Parent = ring

			local endPx = math.floor(780 * cfg.TargetScale)
			local tw1 = TweenService:Create(ring, TweenInfo.new(cfg.Dur, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				Size = UDim2.fromOffset(endPx, endPx),
			})
			local tw2 = TweenService:Create(stroke, TweenInfo.new(cfg.Dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Transparency = 1,
				Thickness = 1,
			})
			tw1:Play()
			tw2:Play()
			tw1.Completed:Once(function()
				if ring.Parent then ring:Destroy() end
			end)
		end)
	end

	-- Subtle optical FOV punch & micro-blur
	if isDofEnabled() then
		_impactBlur = math.max(_impactBlur, 5.5 * str)
		_fovPunch = math.clamp(_fovPunch + 4.8 * str, -8, 11)
	end
	DistortionFX.ChromaticPulse(0.65 * str, 0.32)
end

function DistortionFX.SetSpeedWarp(alpha: number, color: Color3?)
	_warpTargetAlpha = math.clamp(alpha, 0, 1)
	if color then
		_warpColor = color
	end
end

local _hazeColor: Color3? = nil

function DistortionFX.SetHeatHaze(alpha: number, color: Color3?)
	_hazeTargetAlpha = math.clamp(alpha, 0, 1)
	if color and color ~= _hazeColor then
		_hazeColor = color
		if _hazeTop then _hazeTop.BackgroundColor3 = color end
		if _hazeBot then _hazeBot.BackgroundColor3 = color end
	end
end

function DistortionFX.SetModalDOF(active: boolean, forceReset: boolean?)
	if forceReset then
		_modalDofCount = if active then 1 else 0
	elseif active then
		_modalDofCount += 1
	else
		_modalDofCount = math.max(0, _modalDofCount - 1)
	end
end

-- Binds Cyan & Crimson chromatic split ghost TextLabels behind any hero display TextLabel
function DistortionFX.AttachChromaticText(label: TextLabel, maxSplitPx: number?, baseSplitPx: number?): ChromaticTextHandle
	local maxPx = maxSplitPx or 6
	local basePx = baseSplitPx or 0

	-- In Roblox ZIndexBehavior.Sibling, parent ghosts as siblings behind label whenever no UILayout interferes
	local parentInst = label.Parent
	local canBeSibling = parentInst ~= nil and parentInst:FindFirstChildOfClass("UILayout") == nil
	if canBeSibling and label.ZIndex < 2 then
		label.ZIndex = 2
	end

	local function makeGhost(name: string, color: Color3): TextLabel
		local g = Instance.new("TextLabel")
		g.Name = name
		g.Size = if canBeSibling then label.Size else UDim2.fromScale(1, 1)
		g.AnchorPoint = if canBeSibling then label.AnchorPoint else Vector2.zero
		g.Position = if canBeSibling then label.Position else UDim2.fromOffset(0, 0)
		g.Rotation = if canBeSibling then label.Rotation else 0
		g.BackgroundTransparency = 1
		g.BorderSizePixel = 0
		g.Active = false
		g.Font = label.Font
		g.Text = label.Text
		g.TextSize = label.TextSize
		g.TextScaled = label.TextScaled
		g.TextWrapped = label.TextWrapped
		g.TextXAlignment = label.TextXAlignment
		g.TextYAlignment = label.TextYAlignment
		g.TextColor3 = color
		g.TextTransparency = 1
		g.TextStrokeTransparency = 1
		g.ZIndex = math.max(1, label.ZIndex - 1)
		g.Visible = false
		g.Parent = if canBeSibling then parentInst else label
		return g
	end

	local cyan = makeGhost("ChromaGhostCyan", CYAN_FRINGE)
	local red = makeGhost("ChromaGhostRed", RED_FRINGE)

	local conn = label:GetPropertyChangedSignal("Text"):Connect(function()
		cyan.Text = label.Text
		red.Text = label.Text
	end)

	local token = newproxy(false)
	local entry: GhostEntry = {
		Source = label,
		CyanGhost = cyan,
		RedGhost = red,
		MaxSplitPx = maxPx,
		BaseSplitPx = basePx,
		LastSplitPx = -1,
		LastBaseP = nil,
		Conn = conn,
	}
	_ghosts[token] = entry

	return {
		SyncText = function(_self, text: string?)
			local t = if text ~= nil then text else label.Text
			cyan.Text = t
			red.Text = t
		end,
		SetIntensity = function(_self, px: number)
			entry.BaseSplitPx = math.clamp(px, 0, maxPx * 1.5)
		end,
		Destroy = function(_self)
			_ghosts[token] = nil
			if entry.Conn then entry.Conn:Disconnect() end
			if cyan.Parent then cyan:Destroy() end
			if red.Parent then red:Destroy() end
		end,
	}
end

function DistortionFX.Destroy()
	if not _initialized then
		return
	end
	_initialized = false
	if _renderConn then
		_renderConn:Disconnect()
		_renderConn = nil
	end
	for _, u in ipairs(_unsubs) do
		u:Disconnect()
	end
	table.clear(_unsubs)
	for token, entry in pairs(_ghosts) do
		if entry.Conn then entry.Conn:Disconnect() end
		if entry.CyanGhost.Parent then entry.CyanGhost:Destroy() end
		if entry.RedGhost.Parent then entry.RedGhost:Destroy() end
		_ghosts[token] = nil
	end
	if _gui then
		_gui:Destroy()
		_gui = nil
	end
	_root = nil
	if _blurEffect then
		_blurEffect:Destroy()
		_blurEffect = nil
	end
	if _colorEffect then
		_colorEffect:Destroy()
		_colorEffect = nil
	end
	if _fovBase ~= nil then
		local cam = workspace.CurrentCamera
		if cam then cam.FieldOfView = _fovBase end
		_fovBase = nil
	end
end

return DistortionFX
