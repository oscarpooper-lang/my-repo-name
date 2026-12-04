--!strict
local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local UIStore = require(Core:WaitForChild("UIStore"))
local UIKit = require(Core:WaitForChild("UIKit"))
local Trove = require(Core:WaitForChild("Trove"))
local InputController = require(Root:WaitForChild("Controllers"):WaitForChild("InputController"))
local UserInputService = game:GetService("UserInputService")

local SettingsView = {}

function SettingsView.New(modalParent: Instance)
	local trove = Trove.New()
	local modal = UIKit.ArcadeModal({ HeaderTop = UITheme.Chrome.Stroke, HeaderBottom = Color3.fromHex('#1E1B4B'),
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

	-- CONTROLS: session-local keyboard/mouse remapping (README contract).
	-- Rows are appended AFTER the stock toggles so the smoke suite's
	-- first-row toggle lookup keeps resolving to PerspectiveHUD.
	local MONSTER_BINDS: { { Id: string, Label: string } } = {
		{ Id = "BREATH", Label = "BREATH — Atomic Beam" },
		{ Id = "MODE", Label = "MODE — Beam Mode" },
		{ Id = "CLAW", Label = "CLAW — Swipe" },
		{ Id = "TAIL", Label = "TAIL — Tail Whip" },
		{ Id = "STOMP", Label = "STOMP — Ground Slam" },
		{ Id = "ROAR", Label = "ROAR — Alpha Roar" },
		{ Id = "POSE", Label = "POSE — Victory Pose" },
	}
	local RUNNER_BINDS: { { Id: string, Label: string } } = {
		{ Id = "PUNCH", Label = "PUNCH — Charged Punch" },
		{ Id = "DASH", Label = "DASH — Air Dash" },
		{ Id = "SLIDE", Label = "SLIDE — Power Slide" },
	}

	local keyButtons: { [string]: UIKit.BevelButtonHandle } = {}
	local capturing: string? = nil
	local captureConn: RBXScriptConnection? = nil
	-- Forward: row buttons arm capture, but the capture fns need the
	-- status label created after the rows, so they are defined below.
	local startCapture: (string) -> ()

	local function addSectionHeader(text: string)
		UIKit.StrokedLabel({
			Text = text,
			Font = UITheme.Fonts.DisplayBold,
			TextSize = 13,
			TextColor3 = UITheme.Colors.Gold,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -6, 0, 22),
			Parent = scroll,
		})
	end

	local function addKeybindRow(actionId: string, label: string, accent: Color3)
		local row = UIKit.Panel({ Size = UDim2.new(1, -6, 0, 46), Accent = accent, Parent = scroll })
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
			Text = InputController.RawLabel(actionId),
			Accent = accent,
			Size = UDim2.fromOffset(92, 32),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Parent = row,
			OnClick = function() startCapture(actionId) end,
		})
		btn.Root.ZIndex = 7
		keyButtons[actionId] = btn
		trove:Add(btn)
	end

	addSectionHeader("KEYBINDS — CLICK A KEY, THEN PRESS")
	addSectionHeader("MONSTER")
	for _, b in ipairs(MONSTER_BINDS) do addKeybindRow(b.Id, b.Label, UITheme.Colors.MonsterCrimson) end
	addSectionHeader("RUNNER")
	for _, b in ipairs(RUNNER_BINDS) do addKeybindRow(b.Id, b.Label, UITheme.Colors.RunnerCyan) end

	local statusLabel = UIKit.StrokedLabel({
		Text = "",
		Font = UITheme.Fonts.Header,
		TextSize = 12,
		TextColor3 = UITheme.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, -6, 0, 20),
		Parent = scroll,
	})

	local function refreshKeybinds()
		for action, btn in pairs(keyButtons) do
			if action ~= capturing then
				btn:SetText(InputController.RawLabel(action))
				btn:SetSelected(false)
			end
		end
	end

	local function cancelCapture()
		if captureConn then
			captureConn:Disconnect()
			captureConn = nil
		end
		capturing = nil
		refreshKeybinds()
	end

	local function onCaptureInput(input: InputObject)
		local action = capturing
		if not action then return end
		local t = input.UserInputType
		if t == Enum.UserInputType.Keyboard and input.KeyCode == Enum.KeyCode.Escape then
			statusLabel.Text = "Remap cancelled."
			cancelCapture()
			return
		end
		-- Keyboard/mouse only: gamepad Matches() uses fixed per-action
		-- glyphs, so captured pad buttons would silently never fire.
		if t ~= Enum.UserInputType.Keyboard
			and t ~= Enum.UserInputType.MouseButton1
			and t ~= Enum.UserInputType.MouseButton2
		then
			statusLabel.Text = "Keyboard and mouse only — gamepad uses fixed glyphs."
			return
		end
		local key = InputController.FromInput(input)
		if not key then
			statusLabel.Text = "That input can't be bound."
			return
		end
		local _, msg = InputController.Set(action, key)
		statusLabel.Text = msg
		cancelCapture()
	end

	startCapture = function(action: string)
		cancelCapture()
		capturing = action
		local btn = keyButtons[action]
		if btn then
			btn:SetText("...")
			btn:SetSelected(true)
		end
		statusLabel.Text = "Press a key for " .. action .. " (Esc cancels)."
		captureConn = trove:Add(UserInputService.InputBegan:Connect(onCaptureInput))
	end

	trove:Add(UIStore.OnChange("InputBindings", function() refreshKeybinds() end))

	-- Reset Keybinds
	local resetBtn = UIKit.BevelButton({
		Text = "RESET KEYBINDS TO DEFAULT",
		Icon = "Refresh",
		Accent = UITheme.Colors.MonsterCrimson,
		Size = UDim2.new(1, -6, 0, 42),
		Parent = scroll,
		OnClick = function()
			cancelCapture()
			InputController.Reset()
			statusLabel.Text = "Keybinds reset to defaults."
		end,
	})
	trove:Add(resetBtn)

	return {
		Open = function() modal:Open() end,
		Close = function() modal:Close() end,
		Destroy = function() trove:Destroy() end,
	}
end

return SettingsView
