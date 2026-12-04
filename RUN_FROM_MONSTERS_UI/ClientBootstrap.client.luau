--!strict
--[[
	RUN FROM MONSTERS UI — ClientBootstrap.client.luau
	Place in StarterPlayer > StarterPlayerScripts (LocalScript).
	All modules live in ReplicatedStorage > RUN_FROM_MONSTERS_UI.
	AAA Upgrade: Initializes Core/PerspectiveRig (3D Curved Visor HUD) & Core/DistortionFX (Chromatic/Glitch/DOF).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Root = ReplicatedStorage:WaitForChild("RUN_FROM_MONSTERS_UI")
local Core = Root:WaitForChild("Core")
local Components = Root:WaitForChild("Components")
local Controllers = Root:WaitForChild("Controllers")
local Views = Root:WaitForChild("Views")

local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local UIAnimator = require(Core:WaitForChild("UIAnimator"))
local UISounds = require(Core:WaitForChild("UISounds"))
local Spring = require(Core:WaitForChild("Spring"))
local Trove = require(Core:WaitForChild("Trove"))
local PerspectiveRig = require(Core:WaitForChild("PerspectiveRig"))
local DistortionFX = require(Core:WaitForChild("DistortionFX"))
local GameFeel = require(Core:WaitForChild("GameFeel"))
local GameBridge = require(Root:WaitForChild("GameBridge"))
local Toast = require(Components:WaitForChild("Toast"))

local InputController = require(Controllers:WaitForChild("InputController"))
local SettingsController = require(Controllers:WaitForChild("SettingsController"))
local MarketplaceController = require(Controllers:WaitForChild("MarketplaceController"))

local SharedHUD = require(Views:WaitForChild("SharedHUD"))
local LobbyDock = require(Views:WaitForChild("LobbyDock"))
local RunnerHUD = require(Views:WaitForChild("RunnerHUD"))
local MonsterHUD = require(Views:WaitForChild("MonsterHUD"))
local ShopView = require(Views:WaitForChild("ShopView"))
local LockerView = require(Views:WaitForChild("LockerView"))
local LobbyDataView = require(Views:WaitForChild("LobbyDataView"))
local SettingsView = require(Views:WaitForChild("SettingsView"))
local SpectatorView = require(Views:WaitForChild("SpectatorView"))
local LoadingView = require(Views:WaitForChild("LoadingView"))
local RoleRevealView = require(Views:WaitForChild("RoleRevealView"))
local ResultsView = require(Views:WaitForChild("ResultsView"))
local PreviewToolbar = require(Views:WaitForChild("PreviewToolbar"))

local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
local trove = Trove.New()

SafeZone.Init()
GameBridge.Init()
MarketplaceController.Init()
InputController.Restore()
InputController.StartModeTracking()

-- Initialize AAA 3D Perspective Visor Rig & Optical Distortion Engine
PerspectiveRig.Init()
DistortionFX.Init(playerGui)
GameFeel.Init(playerGui)

local _settingsCtrl = trove:Add(SettingsController.New())
local shared = trove:Add(SharedHUD.New(playerGui))
local dock = trove:Add(LobbyDock.New(shared.SafeRoot))
local globalToast = trove:Add(Toast.New(shared.SafeRoot))

trove:Add(UIStore.OnEvent("Toast", function(payload)
	if type(payload) == "table" and type(payload.Text) == "string" then
		globalToast:Show(payload.Text, payload.Tone, payload.Duration)
	elseif type(payload) == "string" then
		globalToast:Show(payload, "Gold")
	end
end))

local modalGui, modalSafe = SafeZone.CreateGui(playerGui, "RFM_Modals", 50, "Modal")
trove:Add(modalGui)

local shop = trove:Add(ShopView.New(modalSafe))
local locker = trove:Add(LockerView.New(modalSafe))
local quests = trove:Add(LobbyDataView.New(modalSafe, "QUESTS"))
local leaderboard = trove:Add(LobbyDataView.New(modalSafe, "LEADERBOARD"))
local settings = trove:Add(SettingsView.New(modalSafe))

local runner = trove:Add(RunnerHUD.New(playerGui))
local monster = trove:Add(MonsterHUD.New(playerGui))
local spectator = trove:Add(SpectatorView.New(playerGui))
local loading = trove:Add(LoadingView.New(playerGui))
local reveal = trove:Add(RoleRevealView.New(playerGui))
local results = trove:Add(ResultsView.New(playerGui))

if GameBridge.IsPreview then
	trove:Add(PreviewToolbar.New(playerGui))
end

local function closeModals()
	shop:Close(); locker:Close(); quests:Close(); leaderboard:Close(); settings:Close()
	dock:SetSelected(nil)
	DistortionFX.SetModalDOF(false, true)
end

trove:Connect(dock.OnNavigate, function(id: string)
	shop:Close(); locker:Close(); quests:Close(); leaderboard:Close(); settings:Close()
	if id == "SHOP" then shop:Open("MONSTERS")
	elseif id == "LOCKER" then locker:Open()
	elseif id == "TRAILS" then shop:Open("RUNNER TRAILS")
	elseif id == "QUESTS" then quests:Open()
	elseif id == "LEADERBOARD" then leaderboard:Open()
	elseif id == "SETTINGS" then settings:Open()
	else dock:SetSelected(nil) end
end)

local lastReveal = ""
local function render()
	local phase = UIStore.Get("RoundPhase") or "INTERMISSION"
	local role = UIStore.Get("PlayerRole") or "LOBBY"
	local inLobby = (phase == "INTERMISSION" or phase == "WAITING")
	local active = (phase == "ACTIVE")

	UITheme.ApplyRolePalette(if inLobby then "LOBBY" else role)

	dock.Root.Visible = inLobby
	shared.Root.Enabled = (phase ~= "DEPLOYING")
	shared.TopbarGui.Enabled = (phase ~= "DEPLOYING")
	runner:SetVisible(active and role == "RUNNER")
	monster:SetVisible(active and role == "MONSTER")
	spectator:SetVisible(active and role == "SPECTATOR")
	loading:SetVisible(phase == "DEPLOYING")
	results:SetVisible(phase == "ENDED")

	if not inLobby then
		closeModals()
	end

	local key = if active and (role == "RUNNER" or role == "MONSTER") then role else ""
	if key ~= lastReveal then
		lastReveal = key
		if key ~= "" then reveal:Show(role) else reveal:Hide() end
	end
end

trove:Add(UIStore.OnChange("RoundPhase", render))
trove:Add(UIStore.OnChange("PlayerRole", render))
render()

script.Destroying:Connect(function()
	trove:Destroy()
	PerspectiveRig.Destroy()
	DistortionFX.Destroy()
	GameFeel.Destroy()
	InputController.StopModeTracking()
	MarketplaceController.Destroy()
	GameBridge.Destroy()
	UIAnimator.Destroy()
	UISounds.Destroy()
	SafeZone.Destroy()
	Spring.StopAll()
	UIStore.ClearAll()
end)
