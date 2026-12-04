--!strict
--[[
	RUN FROM MONSTERS UI — Views/PreviewToolbar.luau
	Studio-verified: collapsed by default at bottom-left, includes 1-click AAA Perspective & Distortion triggers!
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local UIKit = require(Core:WaitForChild("UIKit"))
local PerspectiveRig = require(Core:WaitForChild("PerspectiveRig"))
local DistortionFX = require(Core:WaitForChild("DistortionFX"))
local Trove = require(Core:WaitForChild("Trove"))
local GameBridge = require(Root:WaitForChild("GameBridge"))

local PreviewToolbar = {}

function PreviewToolbar.New(playerGui: Instance)
	local trove = Trove.New()
	local gui, safe = SafeZone.CreateGui(playerGui, "RFM_DevPreview", 90, "HUD")
	trove:Add(gui)

	local expanded = false
	local toggleBtn = UIKit.BevelButton({
		Name = "PreviewToggle",
		Text = "DEV",
		TopColor = Color3.fromHex("#FBBF24"),
		BottomColor = Color3.fromHex("#B45309"),
		Size = UDim2.fromOffset(74, 34),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -10),
		TextSize = 12,
		Parent = safe,
	})
	trove:Add(toggleBtn)

	local tray = UIKit.Panel({
		Name = "PreviewTray",
		Size = UDim2.new(1, -106, 0, 42),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 94, 1, -6),
		Accent = UITheme.Colors.Gold,
		Radius = 12,
		Parent = safe,
	})
	tray.Visible = false

	local scroll = UIKit.New("ScrollingFrame", {
		Size = UDim2.new(1, -12, 1, -6),
		Position = UDim2.fromOffset(6, 3),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.fromOffset(0, 0),
		ZIndex = 6,
		Parent = tray,
	}, {
		UIKit.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
		}),
	})

	local function addAction(label: string, topC: Color3, fn: () -> ())
		local b = UIKit.BevelButton({
			Text = label,
			TopColor = topC,
			Size = UDim2.fromOffset(82, 30),
			TextSize = 10,
			Parent = scroll,
			OnClick = fn,
		})
		b.Root.ZIndex = 7
		trove:Add(b)
	end

	addAction("LOBBY",    Color3.fromHex("#38BDF8"), function() UIStore.Patch({ PlayerRole = "LOBBY",     RoundPhase = "INTERMISSION", RoundTimeRemaining = 30 }) end)
	addAction("DEPLOY",   Color3.fromHex("#818CF8"), function() UIStore.Patch({ PlayerRole = "LOBBY",     RoundPhase = "DEPLOYING",    RoundTimeRemaining = 8 }) end)
	addAction("RUNNER",   Color3.fromHex("#34D399"), function() UIStore.Patch({ PlayerRole = "RUNNER",    RoundPhase = "ACTIVE",       RoundTimeRemaining = 180, MovementSpeed = 42, MovementState = "WALL_RUN", FlowMomentum = 0.85 }) end)
	addAction("MONSTER",  Color3.fromHex("#FF4E5C"), function() UIStore.Patch({ PlayerRole = "MONSTER",   RoundPhase = "ACTIVE",       RoundTimeRemaining = 180, MonsterRampage = 0.72 }) end)
	addAction("SPECTATE", Color3.fromHex("#94A3B8"), function() UIStore.Patch({ PlayerRole = "SPECTATOR", RoundPhase = "ACTIVE",       RoundTimeRemaining = 180 }) end)
	addAction("ENDED",    Color3.fromHex("#FBBF24"), function() UIStore.Patch({ RoundPhase = "ENDED" }) end)
	addAction("+ COIN",   Color3.fromHex("#FBBF24"), function() GameBridge.MockCollectCoin() end)
	addAction("DAMAGE",   Color3.fromHex("#FF4E5C"), function() GameBridge.MockTakeDamage() end)
	addAction("+ CITY",   Color3.fromHex("#FF7A1A"), function() GameBridge.MockIncreaseDestruction() end)
	addAction("BEAM",     Color3.fromHex("#38BDF8"), function() GameBridge.MockFireBeam() end)

	-- 1-Click AAA Optical Distortion & 3D Visor Test Triggers
	addAction("GLITCH",   Color3.fromHex("#FF3B9A"), function()
		DistortionFX.GlitchBurst(1.0, 0.35, UITheme.Colors.MomentumPink)
		PerspectiveRig.AddImpulse(Vector3.new(0, -0.06, -0.14), Vector3.new(4, -5, 6))
	end)
	addAction("SHOCK",    Color3.fromHex("#48E0FF"), function()
		DistortionFX.Shockwave(Vector2.new(0.5, 0.5), UITheme.Colors.RunnerCyan, 1.2)
		PerspectiveRig.AddImpulse(Vector3.new(0, 0.04, -0.18), Vector3.new(-6, 0, 3))
	end)
	addAction("3D HUD",   Color3.fromHex("#B86BFF"), function()
		local cur = table.clone(UIStore.Get("Settings") or {})
		cur.PerspectiveHUD = not (cur.PerspectiveHUD ~= false)
		UIStore.Set("Settings", cur)
		UIStore.EmitEvent("Toast", { Text = if cur.PerspectiveHUD then "3D CURVED VISOR: ON" else "3D CURVED VISOR: OFF (2D)", Tone = "Cyan" })
	end)

	trove:Connect(toggleBtn.OnActivated, function()
		expanded = not expanded
		tray.Visible = expanded
		toggleBtn:SetText(if expanded then "HIDE" else "DEV")
	end)

	return { Destroy = function() trove:Destroy() end }
end

return PreviewToolbar
