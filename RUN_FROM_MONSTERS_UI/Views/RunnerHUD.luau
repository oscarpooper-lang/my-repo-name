--!strict
--[[
	RUN FROM MONSTERS UI — Views/RunnerHUD.luau
	Diegetic horror-tension kinetic Runner HUD:
	  - Cold tactical slate-cyan Role Palette Swap
	  - Peripheral Stamina Radial Arc (Components/RadialMeter) flashing amber below 25%
	  - Dynamic Heartbeat Vignette + UISounds Danger-Muffle EQ as MonsterDistance collapses
	  - Multi-device glyph swapping (KeyboardMouse / Gamepad) + >=48x48 bottom-right Touch cluster
	  - Rolling speedometer, delayed-trail HP bar, 8-cell Flow Momentum, and Claw Slash VFX
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local Components = Root:WaitForChild("Components")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local Spring = require(Core:WaitForChild("Spring"))
local Juice = require(Core:WaitForChild("Juice"))
local UISounds = require(Core:WaitForChild("UISounds"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local UIKit = require(Core:WaitForChild("UIKit"))
local PerspectiveRig = require(Core:WaitForChild("PerspectiveRig"))
local DistortionFX = require(Core:WaitForChild("DistortionFX"))
local SurfaceFX = require(Core:WaitForChild("SurfaceFX"))
local Trove = require(Core:WaitForChild("Trove"))
local RadialMeter = require(Components:WaitForChild("RadialMeter"))
local GameBridge = require(Root:WaitForChild("GameBridge"))
local InputController = require(Root:WaitForChild("Controllers"):WaitForChild("InputController"))

local RunnerHUD = {}

function RunnerHUD.New(playerGui: Instance)
	local trove = Trove.New()
	local gui, safe = SafeZone.CreateGui(playerGui, "RFM_RunnerHUD", 12, "HUD")
	local overlayGui, overlayRoot = SafeZone.CreateGui(playerGui, "RFM_RunnerOverlay", 9, "Overlay")
	gui.Enabled = false
	overlayGui.Enabled = false
	trove:Add(gui)
	trove:Add(overlayGui)

	--// DIEGETIC HEARTBEAT VIGNETTE & CLAW SLASH OVERLAY ----------------------
	local dangerEdge = UIKit.New("Frame", {
		Name = "DangerVignette",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UITheme.Tokens.Danger.Pulse,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = overlayRoot,
	})
	local vignetteStroke = UIKit.New("UIStroke", {
		Color = UITheme.Tokens.Danger.Pulse,
		Thickness = 26,
		Transparency = 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = dangerEdge,
	})

	local clawSlash = IconRegistry.Create("Claw", UDim2.fromOffset(220, 220), UITheme.Colors.MonsterCrimson)
	clawSlash.AnchorPoint = Vector2.new(0.5, 0.5)
	clawSlash.Position = UDim2.fromScale(0.5, 0.48)
	clawSlash.Rotation = -10
	clawSlash.Visible = false
	clawSlash.Parent = overlayRoot
	local clawScale = UIKit.New("UIScale", { Scale = 1, Parent = clawSlash })

	--// PERIPHERAL STAMINA ARC (Clean diegetic ring beside crosshair/center-right)
	local staminaArc = trove:Add(RadialMeter.New({
		Name = "PeripheralStaminaArc",
		Size = UDim2.fromOffset(74, 74),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 92, 0.5, 42),
		Color = UITheme.Tokens.Runner.Accent,
		TrackColor = UITheme.Tokens.Runner.Surface,
		Thickness = 5,
		Parent = safe,
	}))
	local staminaPctLbl = UIKit.StrokedLabel({
		Text = "100",
		Font = UITheme.Fonts.Mono,
		TextSize = 11,
		TextColor3 = UITheme.Tokens.Runner.Accent,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = staminaArc.Root,
	})

	--// BOTTOM-LEFT KINETIC CLUSTER -------------------------------------------
	local cluster = UIKit.New("Frame", {
		Name = "RunnerKineticHUD",
		Size = UDim2.fromOffset(292, 168),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 18, 1, -18),
		BackgroundColor3 = UITheme.Tokens.Runner.Surface,
		BackgroundTransparency = 0.28,
		BorderSizePixel = 0,
		Parent = safe,
	}, { UIKit.Corner(12), UIKit.InkStroke(2.5, UITheme.Tokens.Runner.Accent), UIKit.Padding(8, 10, 8, 10) })
	SurfaceFX.ApplyTactileMaterial(cluster, {
		Accent = UITheme.Tokens.Runner.Accent,
		Scanlines = true,
		Brackets = true,
		Conduit = true,
		BracketLength = 10,
	})
	SafeZone.AttachAdaptiveScale(cluster, 0.74, 1.2)
	local visorMount = trove:Add(PerspectiveRig.Mount(cluster, {
		Slot = "BottomLeft",
		CanvasSize = Vector2.new(292, 168),
		FallbackParent = safe,
		FallbackAnchorPoint = Vector2.new(0, 1),
		FallbackPosition = UDim2.new(0, 18, 1, -18),
		FallbackSize = UDim2.fromOffset(292, 168),
		Interactive = true,
	}))
	visorMount:SetVisible(false)

	local speedNum = UIKit.StrokedLabel({
		Text = "0",
		Font = UITheme.Fonts.Display,
		TextSize = 46,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(96, 44),
		Parent = cluster,
	})
	UIKit.New("UIScale", { Scale = 1, Parent = speedNum })
	local speedChroma = trove:Add(DistortionFX.AttachChromaticText(speedNum, 6, 0.7))

	local stateTag = UIKit.New("Frame", {
		Position = UDim2.fromOffset(96, 6),
		Size = UDim2.fromOffset(118, 24),
		BackgroundColor3 = UITheme.Tokens.Runner.Accent,
		BorderSizePixel = 0,
		Rotation = -2,
		Parent = cluster,
	}, { UIKit.Corner(8), UIKit.InkStroke(2.5) })
	local stateLbl = UIKit.StrokedLabel({ Text = "IDLE", TextSize = 12, Size = UDim2.fromScale(1, 1), Parent = stateTag })

	UIKit.StrokedLabel({
		Text = "STUDS / SEC",
		TextSize = 10,
		TextColor3 = UITheme.Tokens.Text.Secondary,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(98, 32),
		Size = UDim2.fromOffset(110, 14),
		Parent = cluster,
	})

	local hpLabel = UIKit.StrokedLabel({
		Text = "HP 100 / 100",
		TextSize = 11,
		TextColor3 = UITheme.Colors.SuccessGreen,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(2, 50),
		Size = UDim2.fromOffset(240, 16),
		Parent = cluster,
	})
	local hpMeter = UIKit.TrailingMeter(UDim2.fromOffset(252, 16), UITheme.Colors.SuccessGreen, cluster)
	hpMeter.Root.Position = UDim2.fromOffset(0, 68)
	hpMeter:SetValue(1, true)

	UIKit.StrokedLabel({
		Text = "FLOW MOMENTUM",
		TextSize = 10,
		TextColor3 = UITheme.Colors.MomentumPink,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(2, 90),
		Size = UDim2.fromOffset(160, 14),
		Parent = cluster,
	})
	local flowRow = UIKit.New("Frame", {
		Position = UDim2.fromOffset(0, 106),
		Size = UDim2.fromOffset(236, 11),
		BackgroundTransparency = 1,
		Parent = cluster,
	}, { UIKit.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }) })

	local flowCells: { Frame } = {}
	for _ = 1, 8 do
		local cell = UIKit.New("Frame", {
			Size = UDim2.fromOffset(26, 10),
			BackgroundColor3 = UITheme.Tokens.Runner.Surface,
			BorderSizePixel = 0,
			Parent = flowRow,
		}, { UIKit.Corner(3), UIKit.InkStroke(2) })
		table.insert(flowCells, cell)
	end

	-- Desktop / Gamepad Keycap Pills
	local keyRow = UIKit.New("Frame", {
		Position = UDim2.fromOffset(0, 124),
		Size = UDim2.fromOffset(264, 28),
		BackgroundTransparency = 1,
		Parent = cluster,
	}, { UIKit.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }) })

	local function makeKeyPill(icName: string, action: string, accent: Color3): TextLabel
		local b = UIKit.BevelButton({
			Text = InputController.Label(action),
			Icon = icName,
			TopColor = accent,
			Size = UDim2.fromOffset(82, 28),
			TextSize = 10,
			Parent = keyRow,
			OnClick = function()
				if action == "PUNCH" then GameBridge.RequestPunch(1, true) else GameBridge.RequestRunnerAction(action) end
			end,
		})
		trove:Add(b)
		return b.Label
	end
	local dashLbl = makeKeyPill("Dash", "DASH", UITheme.Colors.Gold)
	local slideLbl = makeKeyPill("RunnerSlide", "SLIDE", UITheme.Colors.MomentumPink)
	local punchLbl = makeKeyPill("RunnerPunch", "PUNCH", UITheme.Tokens.Runner.Accent)

	--// THUMB-ERGONOMIC BOTTOM-RIGHT TOUCH CLUSTER (>=48x48 hit targets!) -----
	local touchCluster = UIKit.New("Frame", {
		Name = "Runner_TouchControls",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -24),
		Size = UDim2.fromOffset(180, 152),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = safe,
	})

	local function makeTouchBtn(text: string, pos: UDim2, sizePx: number, col: Color3, onFire: () -> ())
		local b = UIKit.BevelButton({
			Name = "Touch_" .. text,
			Text = text,
			TopColor = col,
			Size = UDim2.fromOffset(sizePx, sizePx),
			Position = pos,
			TextSize = 12,
			Parent = touchCluster,
			OnClick = onFire,
		})
		SafeZone.EnforceTouchTarget(b.Root, 48)
		trove:Add(b)
	end
	makeTouchBtn("DASH",  UDim2.fromOffset(104, 16), 68, UITheme.Colors.Gold, function() GameBridge.RequestRunnerAction("DASH") end)
	makeTouchBtn("SLIDE", UDim2.fromOffset(16, 82),  64, UITheme.Colors.MomentumPink, function() GameBridge.RequestRunnerAction("SLIDE") end)
	makeTouchBtn("PUNCH", UDim2.fromOffset(100, 92), 68, UITheme.Tokens.Runner.Accent, function() GameBridge.RequestPunch(1, true) end)

	local function syncInputMode()
		local mode = InputController.GetInputMode()
		local isTouch = (mode == "Touch")
		touchCluster.Visible = isTouch
		keyRow.Visible = not isTouch
		dashLbl.Text = InputController.Label("DASH")
		slideLbl.Text = InputController.Label("SLIDE")
		punchLbl.Text = InputController.Label("PUNCH")
	end

	local function applySafe(m: SafeZone.SafeMetrics)
		if not PerspectiveRig.Is3DActive() then
			cluster.Position = UDim2.new(0, m.BottomLeftOffsetX, 1, m.BottomLeftOffsetY)
		end
		syncInputMode()
	end
	applySafe(SafeZone.GetMetrics())
	trove:Connect(SafeZone.Changed, applySafe)

	--// DYNAMIC HEARTBEAT VIGNETTE & LOW-STAMINA AMBER FLASH (RenderStepped) --
	local heartbeatPhase = 0
	local staminaAlpha = 1
	local vignetteParked = false
	trove:Connect(RunService.RenderStepped, function(dt: number)
		if not gui.Enabled then return end
		-- Dynamic heartbeat vignette driven by MonsterDistance / MonsterProximity
		local dist = tonumber(UIStore.Get("MonsterDistance")) or 999
		local prox = tonumber(UIStore.Get("MonsterProximity")) or math.clamp(1 - (dist / 120), 0, 1)
		UISounds.SetDangerMuffle(prox)
		DistortionFX.SetHeatHaze(math.clamp((prox - 0.35) / 0.65, 0, 1), UITheme.Tokens.Danger.Pulse)
		if prox > 0.12 then
			vignetteParked = false
			local bpm = 65 + prox * 95
			local prevBeat = math.floor(heartbeatPhase)
			heartbeatPhase += (bpm / 60) * dt
			if math.floor(heartbeatPhase) > prevBeat and prox > 0.35 then
				UISounds.Play("Heartbeat", 0.95 + prox * 0.2, 0.35 + prox * 0.4)
			end
			local pulse = math.pow(math.max(0, math.sin((heartbeatPhase % 1) * math.pi)), 3)
			vignetteStroke.Transparency = 1 - (prox * (0.28 + 0.52 * pulse))
			dangerEdge.BackgroundTransparency = 1 - (prox * 0.16 * pulse)
		elseif not vignetteParked then
			-- Park once: hide both layers (dangerEdge used to freeze mid-fade here)
			vignetteParked = true
			vignetteStroke.Transparency = 1
			dangerEdge.BackgroundTransparency = 1
		end

		-- Peripheral stamina arc amber flash below 25%
		if staminaAlpha < 0.25 then
			local blink = (math.sin(os.clock() * 14) + 1) * 0.5
			local col = UITheme.Colors.WarningAmber:Lerp(UITheme.Colors.MonsterCrimson, blink)
			staminaArc:SetColor(col)
			staminaPctLbl.TextColor3 = col
		end
	end)

	--// STORE SLICE SUBSCRIPTIONS ---------------------------------------------
	local lastSpeed = 0
	trove:Add(UIStore.OnChange("MovementSpeed", function(spd)
		local n = math.floor(tonumber(spd) or 0)
		Juice.RollNumber(speedNum, lastSpeed, n, 0.18)
		lastSpeed = n
		local warpAlpha = math.clamp((n - 20) / 36, 0, 1)
		speedChroma:SetIntensity(0.7 + warpAlpha * 3.8)
		if gui.Enabled then
			DistortionFX.SetSpeedWarp(warpAlpha, UITheme.Tokens.Runner.Accent)
		end
	end, true))
	trove:Add(UIStore.OnChange("MovementState", function(st)
		local info = (UITheme.MovementStates :: any)[st] or UITheme.MovementStates.IDLE
		stateLbl.Text = info.Label
		stateTag.BackgroundColor3 = info.Color
	end, true))
	trove:Add(UIStore.OnChange("PlayerHealth", function(hp)
		local cur = math.floor(tonumber(hp) or 0)
		local mx = math.max(1, math.floor(tonumber(UIStore.Get("PlayerHealthMax")) or 100))
		hpLabel.Text = string.format("HP %d / %d", cur, mx)
		hpMeter:SetValue(cur / mx)
		hpMeter:SetColor(if cur / mx <= 0.3 then UITheme.Colors.MonsterCrimson else UITheme.Colors.SuccessGreen)
	end, true))
	trove:Add(UIStore.OnChange("PlayerStamina", function(st)
		local cur = tonumber(st) or 100
		local mx = math.max(1, tonumber(UIStore.Get("PlayerStaminaMax")) or 100)
		staminaAlpha = math.clamp(cur / mx, 0, 1)
		staminaArc:SetProgress(staminaAlpha)
		staminaPctLbl.Text = tostring(math.floor(staminaAlpha * 100 + 0.5))
		staminaArc.Root.Visible = staminaAlpha < 0.99
		if staminaAlpha >= 0.25 then
			staminaArc:SetColor(UITheme.Tokens.Runner.Accent)
			staminaPctLbl.TextColor3 = UITheme.Tokens.Runner.Accent
		end
	end, true))
	trove:Add(UIStore.OnChange("FlowMomentum", function(f)
		local lit = math.floor(math.clamp(tonumber(f) or 0, 0, 1) * 8 + 0.5)
		for i, cell in ipairs(flowCells) do
			cell.BackgroundColor3 = if i <= lit then UITheme.Colors.MomentumPink else UITheme.Tokens.Runner.Surface
		end
	end, true))
	trove:Add(UIStore.OnChange("InputBindings", syncInputMode, true))
	trove:Add(UIStore.OnChange("InputMode", syncInputMode, true))

	trove:Add(UIStore.OnEvent("DamageTaken", function()
		if not gui.Enabled then return end
		dangerEdge.BackgroundTransparency = 0.52
		TweenService:Create(dangerEdge, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
		clawSlash.Visible = true
		clawScale.Scale = 1.35
		Spring.Target(clawScale, Spring.Presets.Slam.Damping, Spring.Presets.Slam.Frequency, { Scale = 1 })
		DistortionFX.GlitchBurst(0.95, 0.34, UITheme.Colors.MonsterCrimson)
		DistortionFX.Shockwave(Vector2.new(0.5, 0.5), UITheme.Colors.MonsterCrimson, 1.15)
		PerspectiveRig.AddImpulse(Vector3.new(0, -0.07, -0.16), Vector3.new(6, -4, 7))
		task.delay(0.42, function() if clawSlash.Parent then clawSlash.Visible = false end end)
	end))

	trove:Connect(UserInputService.InputBegan, function(input, gp)
		if gp or not gui.Enabled then return end
		if InputController.Matches(input, "DASH") then GameBridge.RequestRunnerAction("DASH")
		elseif InputController.Matches(input, "SLIDE") then GameBridge.RequestRunnerAction("SLIDE")
		elseif InputController.Matches(input, "PUNCH") then GameBridge.RequestPunch(1, true) end
	end)

	return {
		Root = gui,
		SetVisible = function(_self, v: boolean)
			gui.Enabled = v
			overlayGui.Enabled = v
			visorMount:SetVisible(v)
			if v then
				UITheme.ApplyRolePalette("RUNNER")
			else
				UISounds.SetDangerMuffle(0)
				DistortionFX.SetSpeedWarp(0)
				DistortionFX.SetHeatHaze(0)
			end
		end,
		Destroy = function()
			UISounds.SetDangerMuffle(0)
			trove:Destroy()
		end,
	}
end

return RunnerHUD
