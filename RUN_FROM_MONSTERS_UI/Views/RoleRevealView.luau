--!strict
--[[
	RUN FROM MONSTERS UI — Views/RoleRevealView.luau
	Cinematic 3-beat blackout slam role reveal:
	  Beat 1 (0.00s): Full-screen blackout shutter slam + RoleSlam audio cue + suspense scanline
	  Beat 2 (0.42s): Role emblem & role-palette shockwave burst + spring overshoot slam
	  Beat 3 (1.00s): Tactical directive reveal + HUD Role Palette Swap lock + clean shutter exit
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIAnimator = require(Core:WaitForChild("UIAnimator"))
local Spring = require(Core:WaitForChild("Spring"))
local Juice = require(Core:WaitForChild("Juice"))
local UISounds = require(Core:WaitForChild("UISounds"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local UIKit = require(Core:WaitForChild("UIKit"))
local PerspectiveRig = require(Core:WaitForChild("PerspectiveRig"))
local DistortionFX = require(Core:WaitForChild("DistortionFX"))
local Trove = require(Core:WaitForChild("Trove"))

local RoleRevealView = {}

function RoleRevealView.New(playerGui: Instance)
	local trove = Trove.New()
	local gui, root = SafeZone.CreateGui(playerGui, "RFM_RoleReveal", 40, "Overlay")
	gui.Enabled = false
	trove:Add(gui)

	-- Beat 1: Full-screen blackout scrim + top/bottom cinematic letterbox shutters
	local scrim = UIKit.New("Frame", {
		Name = "BlackoutScrim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UITheme.Tokens.Surface.Base,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = root,
	})
	local topShutter = UIKit.New("Frame", {
		Name = "TopShutter",
		Size = UDim2.new(1, 0, 0.14, 0),
		Position = UDim2.fromScale(0, -0.14),
		BackgroundColor3 = Color3.fromHex("#03050A"),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = root,
	})
	local botShutter = UIKit.New("Frame", {
		Name = "BotShutter",
		AnchorPoint = Vector2.new(0, 1),
		Size = UDim2.new(1, 0, 0.14, 0),
		Position = UDim2.fromScale(0, 1.14),
		BackgroundColor3 = Color3.fromHex("#03050A"),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = root,
	})

	-- Horizontal tension scanline flash
	local scanline = UIKit.New("Frame", {
		Name = "TensionScanline",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.46),
		Size = UDim2.new(0, 0, 0, 3),
		BackgroundColor3 = UITheme.Colors.RunnerCyan,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = root,
	})

	-- Beat 2 & 3: Main Role Slam Card
	local panel = UIKit.Panel({
		Name = "RevealBanner",
		Size = UDim2.fromOffset(560, 210),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.46),
		Accent = UITheme.Colors.RunnerCyan,
		Radius = 16,
		ZIndex = 6,
		Parent = root,
	})
	local panelScale = UIKit.New("UIScale", { Scale = 1, Parent = panel })

	local tagPill = UIKit.StrokedLabel({
		Text = "ROUND ASSIGNMENT",
		Font = UITheme.Fonts.Mono,
		TextSize = 11,
		TextColor3 = UITheme.Tokens.Text.Muted,
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.new(1, -32, 0, 16),
		ZIndex = 7,
		Parent = panel,
	})

	local iconHolder = UIKit.New("Frame", {
		Size = UDim2.fromOffset(72, 72),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 30),
		BackgroundTransparency = 1,
		ZIndex = 7,
		Parent = panel,
	})
	local iconScale = UIKit.New("UIScale", { Scale = 1, Parent = iconHolder })

	local title = UIKit.StrokedLabel({
		Text = "",
		Font = UITheme.Fonts.Display,
		TextSize = 34,
		Position = UDim2.fromOffset(16, 108),
		Size = UDim2.new(1, -32, 0, 40),
		ZIndex = 7,
		Parent = panel,
	})
	local titleChroma = trove:Add(DistortionFX.AttachChromaticText(title, 9, 1.8))

	local sub = UIKit.StrokedLabel({
		Text = "",
		Font = UITheme.Fonts.Body,
		TextSize = 14,
		TextColor3 = UITheme.Tokens.Text.Secondary,
		Position = UDim2.fromOffset(16, 154),
		Size = UDim2.new(1, -32, 0, 36),
		TextWrapped = true,
		ZIndex = 7,
		Parent = panel,
	})

	local serial = 0

	local function hide()
		serial += 1
		gui.Enabled = false
		Spring.Stop(panelScale)
		Spring.Stop(iconScale)
		Spring.Stop(topShutter)
		Spring.Stop(botShutter)
	end

	return {
		Show = function(_self, role: string)
			serial += 1
			local mySerial = serial
			local isMonster = role == "MONSTER"
			local palette = UITheme.ApplyRolePalette(role)
			local col = palette.Accent

			panel.BackgroundColor3 = palette.SurfaceElevated
			local st = panel:FindFirstChildOfClass("UIStroke")
			if st then st.Color = col end
			scanline.BackgroundColor3 = col
			tagPill.Text = if isMonster then "APEX THREAT DETECTED // TOKYO SECTOR" else "EVACUATION PROTOCOL // RUNNER UNIT"
			tagPill.TextColor3 = palette.AccentGlow

			for _, c in ipairs(iconHolder:GetChildren()) do
				if not c:IsA("UIScale") then c:Destroy() end
			end
			IconRegistry.Create(if isMonster then "MonsterActive" else "Runner", UDim2.fromScale(1, 1), col).Parent = iconHolder

			title.Text = if isMonster then "YOU ARE THE KAIJU" else "YOU ARE A RUNNER"
			title.TextColor3 = col
			titleChroma:SyncText(title.Text)
			sub.Text = if isMonster
				then "Raze 55% of Tokyo or eliminate every Runner before time expires."
				else "Outrun the Kaiju or collect 25 Tokyo Coins to force an early victory."

			-- BEAT 1 (0.00s): Blackout shutter slam + scanline tension flash
			gui.Enabled = true
			scrim.BackgroundTransparency = 0.06
			panel.Visible = false
			sub.TextTransparency = 1
			topShutter.Position = UDim2.fromScale(0, -0.14)
			botShutter.Position = UDim2.fromScale(0, 1.14)
			scanline.Size = UDim2.new(0, 0, 0, 3)

			UISounds.Play("Shutter")
			DistortionFX.GlitchBurst(0.88, 0.34, col)
			Spring.Target(topShutter, Spring.Presets.Snap.Damping, Spring.Presets.Snap.Frequency, { Position = UDim2.fromScale(0, 0) })
			Spring.Target(botShutter, Spring.Presets.Snap.Damping, Spring.Presets.Snap.Frequency, { Position = UDim2.fromScale(0, 1) })
			UIAnimator.Play(scanline, TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				Size = UDim2.new(0.82, 0, 0, 3),
			}, "scanline")

			-- BEAT 2 (0.42s): Role Emblem + Slam Impact + Particle Burst
			task.delay(0.42, function()
				if serial ~= mySerial or not gui.Parent then return end
				panel.Visible = true
				panelScale.Scale = 1.38
				iconScale.Scale = 0.4
				UISounds.Play("RoleSlam")
				Spring.Target(panelScale, Spring.Presets.Slam.Damping, Spring.Presets.Slam.Frequency, { Scale = 1 })
				Spring.Target(iconScale, Spring.Presets.Modal.Damping, Spring.Presets.Modal.Frequency, { Scale = 1 })
				UIAnimator.Shake(panel, if isMonster then 10 else 6, 0.28)
				Juice.Ripple(panel, col)
				DistortionFX.Shockwave(Vector2.new(0.5, 0.46), col, if isMonster then 1.45 else 1.15)
				PerspectiveRig.AddImpulse(Vector3.new(0, -0.06, -0.2), Vector3.new(-5, 0, if isMonster then 6 else -4))
				Juice.Burst(root, UDim2.fromScale(0.5, 0.46), { col, palette.AccentGlow, Color3.new(1, 1, 1) }, 14)
			end)

			-- BEAT 3 (1.00s): Tactical Objective Reveal
			task.delay(1.00, function()
				if serial ~= mySerial or not gui.Parent then return end
				UISounds.Play("Tick")
				UIAnimator.Play(sub, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					TextTransparency = 0,
				}, "sub")
			end)

			-- EXIT (2.95s): Shutter open & fade out into live HUD
			task.delay(2.95, function()
				if serial ~= mySerial or not gui.Parent then return end
				Spring.Target(topShutter, Spring.Presets.Snap.Damping, Spring.Presets.Snap.Frequency, { Position = UDim2.fromScale(0, -0.14) })
				Spring.Target(botShutter, Spring.Presets.Snap.Damping, Spring.Presets.Snap.Frequency, { Position = UDim2.fromScale(0, 1.14) })
				UIAnimator.Play(scrim, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					BackgroundTransparency = 1,
				}, "scrimOut")
				task.delay(0.28, function()
					if serial == mySerial and gui.Parent then
						gui.Enabled = false
					end
				end)
			end)
		end,
		Hide = hide,
		Destroy = function()
			hide()
			trove:Destroy()
		end,
	}
end

return RoleRevealView
