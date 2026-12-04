--!strict
local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local UIStore = require(Core:WaitForChild("UIStore"))
local UIKit = require(Core:WaitForChild("UIKit"))
local Trove = require(Core:WaitForChild("Trove"))
local InputController = require(Root:WaitForChild("Controllers"):WaitForChild("InputController"))

local SettingsView = {}

function SettingsView.New(modalParent: Instance)
	local trove = Trove.New()
	local modal = UIKit.ArcadeModal({ HeaderTop = Color3.fromHex('#0284C7'), HeaderBottom = Color3.fromHex('#1E1B4B'),
		Name = "Modal_Settings",
		Title = "SETTINGS & CONTROLS",
		Icon = "Settings",
		Accent = UITheme.Colors.NeutralSilver,
		MaxSize = Vector2.new(640, 520),
		Parent = modalParent,
	})
	trove:Add(modal)

	local scroll = UIKit.New("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 4,
		Parent = modal.Content,
	}, { UIKit.New("UIListLayout", { Padding = UDim.new(0, 8) }) })

	local function updateSetting(key: string, value: any)
		local copy = table.clone(UIStore.Get("Settings") or {})
		copy[key] = value
		UIStore.Set("Settings", copy)
	end

	local function addToggle(label: string, key: string, accent: Color3?)
		local row = UIKit.Panel({ Size = UDim2.new(1, -6, 0, 46), Accent = accent or UITheme.Colors.PanelBorder, Parent = scroll })
		UIKit.StrokedLabel({
			Text = label,
			Font = UITheme.Fonts.Header,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(14, 0),
			Size = UDim2.new(1, -130, 1, 0),
			ZIndex = 6,
			Parent = row,
		})
		local btn = UIKit.BevelButton({
			Text = "ON",
			Accent = accent or UITheme.Colors.RunnerCyan,
			Size = UDim2.fromOffset(92, 32),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Parent = row,
			OnClick = function()
				local cur = (UIStore.Get("Settings") or {})[key]
				updateSetting(key, not cur)
			end,
		})
		btn.Root.ZIndex = 7
		trove:Add(btn)
		trove:Add(UIStore.OnChange("Settings", function(s)
			local on = type(s) == "table" and s[key] == true
			btn:SetText(if on then "ON" else "OFF")
			btn:SetSelected(on)
		end, true))
	end

	-- AAA Perspective & Optical Distortion Controls
	addToggle("3D Curved Visor Perspective HUD", "PerspectiveHUD", UITheme.Colors.RunnerCyan)
	addToggle("Optical Distortion & Chromatic FX", "DistortionFX", UITheme.Colors.MomentumPink)
	addToggle("Modal Depth-of-Field & FOV Punch", "MotionBlurDOF", UITheme.Colors.Purple)
	addToggle("3D Holographic Card Parallax Tilt", "ParallaxTilt", UITheme.Colors.Gold)

	-- Core Gameplay & Graphics Settings
	addToggle("Low Debris Mode (Boosts FPS)", "LowDebrisMode")
	addToggle("Anime Building Outlines", "AnimeOutlines")
	addToggle("High VFX Quality", "VFXQuality")
	addToggle("Hide Parkour HUD", "HideParkourHUD")
	addToggle("Show Keybind Hints", "ShowControlsHints")

	-- Screen Shake cycle button
	local shakeRow = UIKit.Panel({ Size = UDim2.new(1, -6, 0, 46), Accent = UITheme.Colors.PanelBorder, Parent = scroll })
	UIKit.StrokedLabel({ Text = "Screen Shake Intensity", Font = UITheme.Fonts.Header, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -130, 1, 0), ZIndex = 6, Parent = shakeRow })
	local shakeBtn = UIKit.BevelButton({
		Text = "LOW",
		Accent = UITheme.Colors.Gold,
		Size = UDim2.fromOffset(92, 32),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Parent = shakeRow,
		OnClick = function()
			local order = { OFF = "LOW", LOW = "MED", MED = "HIGH", HIGH = "OFF" }
			local cur = (UIStore.Get("Settings") or {}).ScreenShake or "LOW"
			updateSetting("ScreenShake", order[cur] or "LOW")
		end,
	})
	shakeBtn.Root.ZIndex = 7
	trove:Add(shakeBtn)
	trove:Add(UIStore.OnChange("Settings", function(s)
		shakeBtn:SetText(tostring(if type(s) == "table" then s.ScreenShake else "LOW"))
	end, true))

	-- Reset Keybinds
	local resetBtn = UIKit.BevelButton({
		Text = "RESET KEYBINDS TO DEFAULT",
		Icon = "Refresh",
		Accent = UITheme.Colors.MonsterCrimson,
		Size = UDim2.new(1, -6, 0, 42),
		Parent = scroll,
		OnClick = function() InputController.Reset() end,
	})
	trove:Add(resetBtn)

	return {
		Open = function() modal:Open() end,
		Close = function() modal:Close() end,
		Destroy = function() trove:Destroy() end,
	}
end

return SettingsView
