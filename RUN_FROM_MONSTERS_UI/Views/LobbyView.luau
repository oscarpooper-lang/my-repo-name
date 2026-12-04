--!strict
--[[
	RUN FROM MONSTERS — LobbyView.luau
	ReplicatedStorage > RUN_FROM_MONSTERS_UI > Views > LobbyView (ModuleScript)

	Lobby Left Dock: vertical mechanical navigation.
	  SHOP | MONSTERS/LOCKER | TRAILS & PARKOUR | QUESTS | LEADERBOARD | SETTINGS
	+ Monster Chance capsule (gold, server-driven).

	Navigation is coordinated: only one modal open at a time (enforced by
	ClientBootstrap via LobbyController). Dock buttons depress + highlight.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Root = ReplicatedStorage:WaitForChild("RUN_FROM_MONSTERS_UI")
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local Mesh3DForge = require(Root:WaitForChild("Mesh3DForge"))
local UINetwork = require(Root:WaitForChild("UINetwork"))
local UIAnimator = require(Core:WaitForChild("UIAnimator"))
local Components = require(Root:WaitForChild("Components"):WaitForChild("UIComponents"))

export type DockItem = {
	Id: string,
	Label: string,
	Icon: Mesh3DForge.IconKind,
	Accent: Color3,
}

export type LobbyDockHandle = {
	Root: Frame,
	Buttons: {[string]: Components.Button3DHandle},
	SelectedId: string?,
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	OnNavigate: RBXScriptSignal,
	SetSelected: (self: LobbyDockHandle, id: string?) -> (),
	Destroy: (self: LobbyDockHandle) -> (),
}

local LobbyView = {}

local DOCK_ITEMS: {DockItem} = {
	{Id = "SHOP", Label = "SHOP", Icon = "Cart", Accent = UITheme.Colors.RunnerCyan},
	{Id = "LOCKER", Label = "MONSTERS", Icon = "Skull", Accent = UITheme.Colors.MonsterCrimson},
	{Id = "TRAILS", Label = "TRAILS & PARKOUR", Icon = "Trail", Accent = UITheme.Colors.MomentumPink},
	{Id = "QUESTS", Label = "QUESTS", Icon = "Star", Accent = UITheme.Colors.Gold},
	{Id = "LEADERBOARD", Label = "LEADERBOARD", Icon = "Trophy", Accent = UITheme.Colors.Purple},
	{Id = "SETTINGS", Label = "SETTINGS", Icon = "Gear", Accent = UITheme.Colors.NeutralSilver},
}

function LobbyView.NewDock(parent: Instance): LobbyDockHandle
	local isMobile = UITheme.IsMobileViewport(workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720))

	local root = Instance.new("Frame")
	root.Name = "Dock_Lobby"
	root.Size = if isMobile then UDim2.fromOffset(72, 438) else UDim2.fromOffset(220, 438)
	root.Position = UDim2.new(0, 12, 0.5, -219)
	root.BackgroundColor3 = UITheme.Colors.Panel
	root.BorderSizePixel = 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = root
	local s = Instance.new("UIStroke")
	s.Color = Color3.fromHex("#2A3650")
	s.Thickness = 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = root
	root.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = root
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 10)
	pad.PaddingBottom = UDim.new(0, 10)
	pad.Parent = root

	local handle: LobbyDockHandle = {
		Root = root,
		Buttons = {},
		SelectedId = nil,
		_Destroyed = false,
		_connections = {},
	} :: any

	local navigate = Instance.new("BindableEvent")
	handle.OnNavigate = navigate.Event

	for index, item in ipairs(DOCK_ITEMS) do
		local btn = Components.Button3D.New({
			Text = if isMobile then "" else item.Label,
			Icon = item.Icon,
			Accent = item.Accent,
			Size = if isMobile then UDim2.fromOffset(52, 52) else UDim2.new(1, 0, 0, 52),
			TextSize = 13,
		})
		local names: {[string]: string} = {SHOP="Shop", LOCKER="Locker", TRAILS="Trails", QUESTS="Quests", LEADERBOARD="Leaderboard", SETTINGS="Settings"}
		btn.Root.Name = "Dock_" .. (names[item.Id] or item.Id)
		btn.Root.LayoutOrder = index + 1
		btn.Root.Parent = root
		handle.Buttons[item.Id] = btn

		local id = item.Id
		table.insert(handle._connections, btn.OnActivated:Connect(function()
			handle:SetSelected(id)
			navigate:Fire(id)
		end))
		-- Hover: move outward slightly (position feedback, not color alone)
		table.insert(handle._connections, btn.OnStateChanged:Connect(function(newState: string)
			if newState == "Hover" and not isMobile then
				UIAnimator.Play(btn.Root, TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = UDim2.new(0, 6, btn.Root.Position.Y.Scale, btn.Root.Position.Y.Offset)})
			elseif newState == "Normal" then
				UIAnimator.Play(btn.Root, TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = UDim2.new(0, 0, btn.Root.Position.Y.Scale, btn.Root.Position.Y.Offset)})
			end
		end))
	end

	-- Monster Chance capsule (below dock)
	local chance = Instance.new("Frame")
	chance.Name = "Dock_MonsterChance"
	chance.LayoutOrder = 100
	chance.Size = UDim2.new(1, 0, 0, 44)
	chance.BackgroundColor3 = Color3.fromHex("#1A2233")
	chance.BorderSizePixel = 0
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(0, 22)
	cc.Parent = chance
	local cs = Instance.new("UIStroke")
	cs.Color = UITheme.Colors.Gold
	cs.Thickness = 1.5
	cs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	cs.Parent = chance
	chance.Parent = root

	local chanceIcon = Components.Icon3D.New("Crown", UITheme.Colors.Gold, UDim2.fromOffset(28, 28))
	chanceIcon.Frame.Position = UDim2.new(0, 8, 0.5, -14)
	chanceIcon.Frame.Parent = chance

	local chanceLabel = Instance.new("TextLabel")
	chanceLabel.Text = "MONSTER CHANCE 24%"
	chanceLabel.Font = UITheme.Fonts.Header
	chanceLabel.TextSize = if isMobile then 9 else 12
	chanceLabel.TextColor3 = UITheme.Colors.Gold
	chanceLabel.BackgroundTransparency = 1
	chanceLabel.Position = UDim2.new(0, 40, 0, 0)
	chanceLabel.Size = UDim2.new(1, -46, 1, 0)
	chanceLabel.TextXAlignment = Enum.TextXAlignment.Left
	chanceLabel.Parent = chance

	-- Tooltip (hover explains probability)
	local tooltip = Instance.new("TextLabel")
	tooltip.Text = "Chance to be selected as the Monster each round."
	tooltip.Font = UITheme.Fonts.BodyMedium
	tooltip.TextSize = 11
	tooltip.TextColor3 = UITheme.Colors.PrimaryText
	tooltip.BackgroundColor3 = Color3.fromHex("#0C101A")
	tooltip.BorderSizePixel = 0
	tooltip.Size = UDim2.fromOffset(220, 36)
	tooltip.Position = UDim2.new(1, 8, 0, 0)
	tooltip.Visible = false
	tooltip.ZIndex = 50
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0, 6)
	tc.Parent = tooltip
	tooltip.Parent = chance

	local chanceBtn = Instance.new("TextButton")
	chanceBtn.Size = UDim2.fromScale(1, 1)
	chanceBtn.BackgroundTransparency = 1
	chanceBtn.Text = ""
	chanceBtn.Parent = chance
	table.insert(handle._connections, chanceBtn.MouseEnter:Connect(function()
		tooltip.Visible = true
	end))
	table.insert(handle._connections, chanceBtn.MouseLeave:Connect(function()
		tooltip.Visible = false
	end))

	local function refreshChance()
		local v = UINetwork.Get("MonsterChance") or 24
		chanceLabel.Text = string.format("MONSTER CHANCE %d%%", math.floor(v))
		UIAnimator.Pulse(chance, 1.03, 0.3)
	end
	table.insert(handle._connections, UINetwork.OnChanged("MonsterChance", refreshChance))
	refreshChance()

	function handle:SetSelected(id: string?)
		handle.SelectedId = id
		for key, btn in pairs(handle.Buttons) do
			if key == id then
				btn:SetActive(true)
			else
				btn:SetActive(false)
			end
		end
	end

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		for _, conn in ipairs(handle._connections) do
			pcall(function() (conn :: any):Disconnect() end)
		end
		table.clear(handle._connections)
		for _, btn in pairs(handle.Buttons) do
			btn:Destroy()
		end
		chanceIcon:Destroy()
		navigate:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

return LobbyView
