--!strict
--[[
	RUN FROM MONSTERS UI — Views/SpectatorView.luau
	Live spectator command bar with:
	  - Real-time runner telemetry (HP bar, speed in studs/s, movement state, distance to Monster)
	  - Q / E (and Gamepad LB / RB) target cycling + >=48x48 touch-safe prev/next buttons
	  - Camera mode cycle (FOLLOW / ORBIT / FREE)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local UISounds = require(Core:WaitForChild("UISounds"))
local UIKit = require(Core:WaitForChild("UIKit"))
local Trove = require(Core:WaitForChild("Trove"))
local InputController = require(Root:WaitForChild("Controllers"):WaitForChild("InputController"))

local SpectatorView = {}
local CAM_MODES = { "FOLLOW", "ORBIT", "FREE" }

function SpectatorView.New(playerGui: Instance)
	local trove = Trove.New()
	local gui, safe = SafeZone.CreateGui(playerGui, "RFM_SpectatorHUD", 18, "HUD")
	gui.Enabled = false
	trove:Add(gui)

	local bar = UIKit.Panel({
		Name = "SpectatorBar",
		Size = UDim2.fromOffset(520, 96),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Accent = UITheme.Colors.RunnerCyan,
		Radius = 14,
		Parent = safe,
	})
	SafeZone.AttachAdaptiveScale(bar, 0.74, 1.15)

	local prevBtn = trove:Add(UIKit.BevelButton({
		Name = "SpecPrev",
		Text = "[Q]",
		TopColor = UITheme.Colors.PanelElevated,
		Size = UDim2.fromOffset(64, 48),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		TextSize = 12,
		Parent = bar,
	}))
	SafeZone.EnforceTouchTarget(prevBtn.Root, 48)

	local nextBtn = trove:Add(UIKit.BevelButton({
		Name = "SpecNext",
		Text = "[E]",
		TopColor = UITheme.Colors.PanelElevated,
		Size = UDim2.fromOffset(64, 48),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		TextSize = 12,
		Parent = bar,
	}))
	SafeZone.EnforceTouchTarget(nextBtn.Root, 48)

	local center = UIKit.New("Frame", {
		Name = "TelemetryCenter",
		Position = UDim2.fromOffset(82, 8),
		Size = UDim2.new(1, -164, 1, -16),
		BackgroundTransparency = 1,
		Parent = bar,
	})

	local targetLabel = UIKit.StrokedLabel({
		Text = "SPECTATING: NONE",
		Font = UITheme.Fonts.DisplayBold,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.new(0.72, 0, 0, 22),
		Parent = center,
	})

	local camBtn = trove:Add(UIKit.BevelButton({
		Name = "CamModeBtn",
		Text = "FOLLOW",
		TopColor = UITheme.Colors.RunnerCyan,
		Size = UDim2.fromOffset(84, 24),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		TextSize = 10,
		Parent = center,
	}))

	local hpMeter = UIKit.TrailingMeter(UDim2.new(1, 0, 0, 12), UITheme.Colors.SuccessGreen, center)
	hpMeter.Root.Position = UDim2.fromOffset(0, 28)
	hpMeter:SetValue(1, true)

	local telemetryLabel = UIKit.StrokedLabel({
		Text = "HP 100/100  •  0 STUDS/S  •  KAIJU --m",
		Font = UITheme.Fonts.Mono,
		TextSize = 11,
		TextColor3 = UITheme.Tokens.Text.Secondary,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 22),
		Parent = center,
	})

	local idx = 1
	local camModeIdx = 1
	local currentTarget: Player? = nil

	local function syncBadges()
		local mode = InputController.GetInputMode()
		if mode == "Gamepad" then
			prevBtn:SetText("[LB]")
			nextBtn:SetText("[RB]")
		elseif mode == "Touch" then
			prevBtn:SetText("PREV")
			nextBtn:SetText("NEXT")
		else
			prevBtn:SetText("[Q]")
			nextBtn:SetText("[E]")
		end
	end

	local function cycle(delta: number)
		local list = Players:GetPlayers()
		if #list == 0 then
			currentTarget = nil
			targetLabel.Text = "NO ACTIVE RUNNERS"
			return
		end
		idx = ((idx - 1 + delta) % #list) + 1
		local target = list[idx]
		currentTarget = target
		targetLabel.Text = "SPECTATING: " .. string.upper(target.DisplayName)
		UIStore.Set("SpectatorTarget", target.Name)
		if delta ~= 0 then
			UISounds.Play("Tick")
		end
		local hum = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
		if hum and workspace.CurrentCamera then
			workspace.CurrentCamera.CameraSubject = hum
		end
	end

	trove:Connect(prevBtn.OnActivated, function() cycle(-1) end)
	trove:Connect(nextBtn.OnActivated, function() cycle(1) end)
	trove:Connect(camBtn.OnActivated, function()
		camModeIdx = (camModeIdx % #CAM_MODES) + 1
		local nextCam = CAM_MODES[camModeIdx]
		camBtn:SetText(nextCam)
		UIStore.Set("SpectatorMode", nextCam)
	end)

	-- Q / E and Gamepad LB / RB cycling
	trove:Connect(UserInputService.InputBegan, function(input: InputObject, gp: boolean)
		if gp or not gui.Enabled then return end
		if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonL1 then
			cycle(-1)
		elseif input.KeyCode == Enum.KeyCode.E or input.KeyCode == Enum.KeyCode.ButtonR1 then
			cycle(1)
		end
	end)

	-- Live runner telemetry polling (10 Hz to stay zero-overhead)
	local accum = 0
	-- Per-target part cache: re-resolved only when the spectated player (or
	-- their character) changes, instead of walking the hierarchy every tick.
	local cachedChar: Model? = nil
	local cachedHum: Humanoid? = nil
	local cachedHrp: BasePart? = nil
	local lastTelemetry = ""
	trove:Connect(RunService.Heartbeat, function(dt: number)
		if not gui.Enabled then return end
		accum += dt
		if accum < 0.1 then return end
		accum = 0

		local hp, maxHp, speed = 100, 100, 0
		local t = currentTarget
		local char = if t then t.Character else nil
		if char ~= cachedChar then
			cachedChar = char
			cachedHum = if char then char:FindFirstChildOfClass("Humanoid") :: Humanoid? else nil
			local found = if char then char:FindFirstChild("HumanoidRootPart") else nil
			cachedHrp = if found and found:IsA("BasePart") then found else nil
		end
		if cachedHum and not cachedHum.Parent then
			cachedHum = nil
		end
		if cachedHrp and not cachedHrp.Parent then
			cachedHrp = nil
		end
		if cachedHum then
			hp = math.floor(cachedHum.Health)
			maxHp = math.max(1, math.floor(cachedHum.MaxHealth))
		end
		if cachedHrp then
			speed = math.floor(cachedHrp.AssemblyLinearVelocity.Magnitude)
		end

		local dist = tonumber(UIStore.Get("MonsterDistance")) or 999
		local ratio = math.clamp(hp / math.max(1, maxHp), 0, 1)
		hpMeter:SetValue(ratio)
		hpMeter:SetColor(if ratio <= 0.3 then UITheme.Colors.MonsterCrimson else UITheme.Colors.SuccessGreen)
		local text = string.format(
			"HP %d/%d  •  %d STUDS/S  •  KAIJU %s",
			hp, maxHp, speed, if dist < 900 then string.format("%dm", math.floor(dist)) else "--"
		)
		if text ~= lastTelemetry then
			lastTelemetry = text
			telemetryLabel.Text = text
		end
		telemetryLabel.TextColor3 = if dist < 45 then UITheme.Colors.MonsterCrimson else UITheme.Tokens.Text.Secondary
	end)

	local function applySafe(m: SafeZone.SafeMetrics)
		bar.Position = UDim2.new(0.5, 0, 1, -m.BottomCenterLift)
		syncBadges()
	end
	applySafe(SafeZone.GetMetrics())
	trove:Connect(SafeZone.Changed, applySafe)
	trove:Add(UIStore.OnChange("InputMode", syncBadges, true))

	return {
		SetVisible = function(_self, v: boolean)
			gui.Enabled = v
			if v then
				UITheme.ApplyRolePalette("SPECTATOR")
				cycle(0)
			end
		end,
		Destroy = function() trove:Destroy() end,
	}
end

return SpectatorView
