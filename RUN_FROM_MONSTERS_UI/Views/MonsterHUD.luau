--!strict
--[[
	RUN FROM MONSTERS UI — Views/MonsterHUD.luau
	Scorched Crimson-Obsidian Kaiju HUD:
	  - Radial cooldown sweeps (Components/RadialMeter) on every ability slot
	  - Unmistakable audio-visual "READY" slam (Juice.ReadySlam) when an ability unlocks
	  - Multi-device InputMode glyph swapping (KeyboardMouse / Gamepad / Touch >=48x48)
	  - Live sweeping circular Runner Sonar Radar + Beam & Rampage meters
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local Components = Root:WaitForChild("Components")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local Spring = require(Core:WaitForChild("Spring"))
local Juice = require(Core:WaitForChild("Juice"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local UIKit = require(Core:WaitForChild("UIKit"))
local PerspectiveRig = require(Core:WaitForChild("PerspectiveRig"))
local DistortionFX = require(Core:WaitForChild("DistortionFX"))
local SurfaceFX = require(Core:WaitForChild("SurfaceFX"))
local Trove = require(Core:WaitForChild("Trove"))
local RadialMeter = require(Components:WaitForChild("RadialMeter"))
local GameBridge = require(Root:WaitForChild("GameBridge"))
local InputController = require(Root:WaitForChild("Controllers"):WaitForChild("InputController"))

local MonsterHUD = {}

function MonsterHUD.New(playerGui: Instance)
	local trove = Trove.New()
	local gui, safe = SafeZone.CreateGui(playerGui, "RFM_MonsterHUD", 12, "HUD")
	gui.Enabled = false
	trove:Add(gui)

	local bottomDock = UIKit.New("Frame", {
		Name = "KaijuBottomDock",
		Size = UDim2.fromOffset(588, 132),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		BackgroundTransparency = 1,
		Parent = safe,
	})
	SafeZone.AttachAdaptiveScale(bottomDock, 0.72, 1.2)
	local dockMount = trove:Add(PerspectiveRig.Mount(bottomDock, {
		Slot = "BottomCenter",
		CanvasSize = Vector2.new(588, 132),
		FallbackParent = safe,
		FallbackAnchorPoint = Vector2.new(0.5, 1),
		FallbackPosition = UDim2.new(0.5, 0, 1, -16),
		FallbackSize = UDim2.fromOffset(588, 132),
		Interactive = true,
	}))
	dockMount:SetVisible(false)

	-- Dual Core Gauges (Beam + Rampage) in Scorched Crimson-Obsidian surface
	local gaugeRow = UIKit.New("Frame", {
		Size = UDim2.new(1, 0, 0, 42),
		BackgroundTransparency = 1,
		Parent = bottomDock,
	}, { UIKit.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10) }) })

	local beamCard = UIKit.Panel({
		Size = UDim2.new(0.54, -5, 1, 0),
		BackgroundColor3 = UITheme.Tokens.Monster.Surface,
		Accent = UITheme.Colors.BeamBlue,
		Radius = 10,
		Parent = gaugeRow,
	})
	local beamLbl = UIKit.StrokedLabel({
		Text = "ATOMIC BREATH",
		TextSize = 11,
		TextColor3 = UITheme.Colors.BeamBlue,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 14),
		Parent = beamCard,
	})
	local beamMeter = UIKit.TrailingMeter(UDim2.new(1, -20, 0, 11), UITheme.Colors.BeamBlue, beamCard)
	beamMeter.Root.Position = UDim2.fromOffset(10, 22)
	beamMeter:SetValue(1, true)
	Juice.Shimmer(beamCard, 3.6)

	local rageCard = UIKit.Panel({
		Size = UDim2.new(0.46, -5, 1, 0),
		BackgroundColor3 = UITheme.Tokens.Monster.Surface,
		Accent = UITheme.Tokens.Monster.Accent,
		Radius = 10,
		Parent = gaugeRow,
	})
	local rageLbl = UIKit.StrokedLabel({
		Text = "RAMPAGE 0%",
		TextSize = 11,
		TextColor3 = UITheme.Tokens.Monster.Accent,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 14),
		Parent = rageCard,
	})
	local rageMeter = UIKit.TrailingMeter(UDim2.new(1, -20, 0, 11), UITheme.Tokens.Monster.Accent, rageCard)
	rageMeter.Root.Position = UDim2.fromOffset(10, 22)
	rageMeter:SetValue(0, true)

	-- 7-Slot Adaptive Hotbar with Radial Cooldown Sweeps & READY Slams
	local abilityBar = UIKit.New("Frame", {
		Name = "KaijuAbilityBar",
		Size = UDim2.new(1, 0, 0, 82),
		Position = UDim2.fromOffset(0, 48),
		BackgroundTransparency = 1,
		Parent = bottomDock,
	}, {
		UIKit.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, 7),
		}),
	})

	local slotTrove = Trove.New()
	local slotFrames: { GuiObject } = {}
	local slotRefs: { [string]: {
		Button: TextButton,
		Stroke: UIStroke,
		Radial: RadialMeter.RadialMeterHandle,
		CdLabel: TextLabel,
		KeyBadge: TextLabel,
		Accent: Color3,
		WasReady: boolean,
	} } = {}

	local function buildSlots(cascade: boolean?)
		slotTrove:Clean()
		slotTrove = Trove.New()
		table.clear(slotFrames)
		table.clear(slotRefs)

		local abilities = UIStore.Get("MonsterAbilities") or {}
		for _, ab in ipairs(abilities) do
			local accent = ab.Accent or UITheme.Tokens.Monster.Accent
			local slot = UIKit.New("TextButton", {
				Name = "Slot_" .. tostring(ab.Id),
				Size = UDim2.fromOffset(76, 76),
				BackgroundColor3 = UITheme.Tokens.Monster.Elevated,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Text = "",
				Parent = abilityBar,
			}, {
				UIKit.Corner(14),
				UIKit.New("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }),
				UIKit.New("UIAspectRatioConstraint", { AspectRatio = 1 }),
			})
			SafeZone.EnforceTouchTarget(slot, 48)
			slotTrove:Add(slot)

			local stroke = UIKit.InkStroke(3, if ab.Ready then accent else UITheme.Tokens.Text.Muted)
			stroke.Parent = slot
			SurfaceFX.ApplyTactileMaterial(slot, {
				Accent = accent,
				Scanlines = true,
				Brackets = true,
				Conduit = true,
				BracketLength = 6,
			})

			local ic = IconRegistry.Create(tostring(ab.Icon or "Monster"), UDim2.fromOffset(36, 36), accent, true)
			ic.AnchorPoint = Vector2.new(0.5, 0)
			ic.Position = UDim2.new(0.5, 0, 0, 10)
			ic.ZIndex = 4
			ic.Parent = slot

			-- Radial Cooldown Sweep overlay
			local radial = slotTrove:Add(RadialMeter.New({
				Name = "CooldownSweep",
				Size = UDim2.fromOffset(58, 58),
				Position = UDim2.fromScale(0.5, 0.44),
				Color = accent,
				TrackColor = UITheme.Tokens.Monster.Surface,
				Thickness = 4,
				ZIndex = 7,
				Parent = slot,
			}))
			radial.Root.Visible = not ab.Ready

			local cdLbl = UIKit.StrokedLabel({
				Text = "",
				TextSize = 18,
				BackgroundColor3 = UITheme.Tokens.Surface.Base,
				BackgroundTransparency = 0.35,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 9,
				Visible = not ab.Ready,
				Parent = slot,
			})
			UIKit.Corner(14).Parent = cdLbl

			UIKit.StrokedLabel({
				Text = tostring(ab.Name or ab.Id),
				TextSize = 9,
				Position = UDim2.new(0, 2, 1, -18),
				Size = UDim2.new(1, -4, 0, 14),
				ZIndex = 5,
				Parent = slot,
			})

			local keyBadge = UIKit.StrokedLabel({
				Text = InputController.Label(ab.Id),
				TextSize = 9,
				BackgroundColor3 = accent,
				BackgroundTransparency = 0,
				Position = UDim2.fromOffset(-4, -5),
				Size = UDim2.fromOffset(36, 16),
				ZIndex = 10,
				Parent = slot,
			})
			UIKit.Corner(5).Parent = keyBadge
			UIKit.InkStroke(2).Parent = keyBadge

			slotTrove:Add(Juice.AttachSpringButton(slot, slot, { HoverLiftPx = 2, PressScale = 0.94 }))
			slotTrove:Add(SurfaceFX.AttachTilt3D(slot, { MaxRotationDeg = 3.5, ParallaxPx = 5, HoverScale = 1.06, DepthChild = ic, Accent = accent }))
			slotTrove:Connect(slot.Activated, function()
				Juice.Ripple(slot, accent)
				DistortionFX.Shockwave(Vector2.new(0.5, 0.72), accent, if ab.Id == "ROAR" or ab.Id == "STOMP" or ab.Id == "BREATH" then 1.25 else 0.75)
				PerspectiveRig.AddImpulse(Vector3.new(0, -0.05, -0.14), Vector3.new(-4, 0, if ab.Id == "TAIL" then 5 else 2))
				GameBridge.RequestAbility(ab.Id)
			end)

			slotRefs[ab.Id] = {
				Button = slot,
				Stroke = stroke,
				Radial = radial,
				CdLabel = cdLbl,
				KeyBadge = keyBadge,
				Accent = accent,
				WasReady = ab.Ready == true,
			}
			table.insert(slotFrames, slot)
		end

		if cascade and #slotFrames > 0 then
			Juice.CascadeIn(slotFrames, UITheme.Springs.CascadeStep)
		end
	end

	-- Surgical in-place update: updates radial sweeps and triggers "READY" slam without rebuilding DOM!
	local function syncAbilities()
		local abilities = UIStore.Get("MonsterAbilities") or {}
		if #abilities ~= #slotFrames then
			buildSlots(false)
		end
		for _, ab in ipairs(abilities) do
			local ref = slotRefs[ab.Id]
			if not ref then
				buildSlots(false)
				return
			end
			local isReady = ab.Ready == true or (ab.Cooldown or 0) <= 0
			local maxCd = math.max(0.1, tonumber(ab.CooldownMax) or 1)
			local rem = math.max(0, tonumber(ab.Cooldown) or 0)

			ref.KeyBadge.Text = InputController.Label(ab.Id)
			if isReady then
				ref.Radial.Root.Visible = false
				ref.CdLabel.Visible = false
				ref.Stroke.Color = ref.Accent
				if not ref.WasReady and gui.Enabled then
					Juice.ReadySlam(ref.Button, ref.Accent, "READY")
				end
			else
				ref.Radial.Root.Visible = true
				ref.Radial:SetProgress(1 - math.clamp(rem / maxCd, 0, 1))
				ref.CdLabel.Visible = true
				ref.CdLabel.Text = string.format("%.1f", rem)
				ref.Stroke.Color = UITheme.Tokens.Text.Muted
			end
			ref.WasReady = isReady
		end
	end

	-- Live Sweeping Circular Sonar Radar (Bottom-Right)
	local radar = UIKit.New("Frame", {
		Name = "RunnerSonar",
		Size = UDim2.fromOffset(118, 118),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -18, 1, -18),
		BackgroundColor3 = UITheme.Tokens.Monster.Surface,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = safe,
	}, { UIKit.Corner(99), UIKit.InkStroke(3.5, UITheme.Tokens.Monster.Accent) })

	local sweep = UIKit.New("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UITheme.Tokens.Monster.Accent,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Parent = radar,
	}, {
		UIKit.Corner(99),
		UIKit.New("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.2),
				NumberSequenceKeypoint.new(0.35, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}),
	})
	trove:Connect(RunService.RenderStepped, function(dt: number)
		if gui.Enabled and radar.Visible then
			sweep.Rotation = (sweep.Rotation + dt * 135) % 360
		end
	end)

	local radarMount = trove:Add(PerspectiveRig.Mount(radar, {
		Slot = "BottomRight",
		CanvasSize = Vector2.new(118, 118),
		FallbackParent = safe,
		FallbackAnchorPoint = Vector2.new(1, 1),
		FallbackPosition = UDim2.new(1, -18, 1, -18),
		FallbackSize = UDim2.fromOffset(118, 118),
		Interactive = false,
	}))
	radarMount:SetVisible(false)

	local function applySafe(m: SafeZone.SafeMetrics)
		if not PerspectiveRig.Is3DActive() then
			bottomDock.Position = UDim2.new(0.5, 0, 1, -m.BottomCenterLift)
			radar.Position = UDim2.new(1, -18, 1, m.BottomRightOffsetY)
		end
		radar.Visible = m.Breakpoint == "DESKTOP"
	end
	applySafe(SafeZone.GetMetrics())
	trove:Connect(SafeZone.Changed, applySafe)

	trove:Add(UIStore.OnChange("MonsterAbilities", syncAbilities, true))
	trove:Add(UIStore.OnChange("InputMode", syncAbilities, true))
	trove:Add(UIStore.OnChange("InputBindings", syncAbilities, true))
	trove:Add(UIStore.OnChange("BeamMode", function(mode)
		local info = (UITheme.BeamModes :: any)[mode] or UITheme.BeamModes.ATOMIC
		beamLbl.Text = info.Label .. " BREATH"
		beamLbl.TextColor3 = info.Color
		beamMeter:SetColor(info.Color)
	end, true))
	trove:Add(UIStore.OnChange("BeamFuel", function(f) beamMeter:SetValue(tonumber(f) or 0) end, true))
	trove:Add(UIStore.OnChange("MonsterRampage", function(r)
		local v = math.clamp(tonumber(r) or 0, 0, 1)
		rageLbl.Text = string.format("RAMPAGE %d%%", math.floor(v * 100))
		rageMeter:SetValue(v)
		if gui.Enabled then
			DistortionFX.SetHeatHaze(math.clamp((v - 0.35) / 0.65, 0, 1), UITheme.Tokens.Monster.Accent)
		end
	end, true))

	trove:Connect(UserInputService.InputBegan, function(input, gp)
		if gp or not gui.Enabled then return end
		for _, action in ipairs({ "BREATH", "MODE", "CLAW", "TAIL", "STOMP", "ROAR", "POSE" }) do
			if InputController.Matches(input, action) then
				GameBridge.RequestAbility(action)
				break
			end
		end
	end)

	return {
		Root = gui,
		SetVisible = function(_self, v: boolean)
			gui.Enabled = v
			dockMount:SetVisible(v)
			radarMount:SetVisible(v)
			if v then
				UITheme.ApplyRolePalette("MONSTER")
				buildSlots(true)
			else
				DistortionFX.SetHeatHaze(0)
			end
		end,
		Destroy = function()
			slotTrove:Destroy()
			trove:Destroy()
		end,
	}
end

return MonsterHUD
