--!strict
--[[
	RUN FROM MONSTERS UI v3 — Views/LobbyDock.luau
	Floating 2-column glossy squircle arcade buttons (NO giant gray sidebar box!)
	+ beveled gold Kaiju Chance ribbon. Clears Roblox Topbar & Chat!
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local UIKit = require(Core:WaitForChild("UIKit"))
local Trove = require(Core:WaitForChild("Trove"))

local LobbyDock = {}

local ITEMS = {
	{ Id = "SHOP",        Label = "SHOP",     Icon = "Shop",        Top = Color3.fromHex("#38BDF8"), Bot = Color3.fromHex("#0369A1"), Notif = "!" },
	{ Id = "LOCKER",      Label = "LOCKER",   Icon = "Locker",      Top = Color3.fromHex("#A855F7"), Bot = Color3.fromHex("#6B21A8") },
	{ Id = "TRAILS",      Label = "TRAILS",   Icon = "RunnerTrail", Top = Color3.fromHex("#F472B6"), Bot = Color3.fromHex("#BE185D") },
	{ Id = "QUESTS",      Label = "QUESTS",   Icon = "Quests",      Top = Color3.fromHex("#FBBF24"), Bot = Color3.fromHex("#B45309"), Notif = "2" },
	{ Id = "LEADERBOARD", Label = "RANKS",    Icon = "Leaderboard", Top = Color3.fromHex("#818CF8"), Bot = Color3.fromHex("#3730A3") },
	{ Id = "SETTINGS",    Label = "SETTINGS", Icon = "Settings",    Top = Color3.fromHex("#64748B"), Bot = Color3.fromHex("#334155") },
}

function LobbyDock.New(safeParent: Instance)
	local trove = Trove.New()
	local onNavigate = trove:Add(Instance.new("BindableEvent"))

	-- Transparent floating container (NO ugly heavy sidebar box!)
	local rail = UIKit.New("Frame", {
		Name = "LobbyArcadeRail",
		Size = UDim2.fromOffset(152, 290),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.54, 0),
		BackgroundTransparency = 1,
		Parent = safeParent,
	})
	SafeZone.AttachAdaptiveScale(rail, 0.75, 1.2)


	local grid = UIKit.New("Frame", {
		Size = UDim2.fromOffset(152, 236),
		BackgroundTransparency = 1,
		Parent = rail,
	}, {
		UIKit.New("UIGridLayout", {
			CellSize = UDim2.fromOffset(68, 68),
			CellPadding = UDim2.fromOffset(10, 12),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local buttons: { [string]: UIKit.SquircleHandle } = {}
	local selectedId: string? = nil

	local function setSelected(id: string?)
		selectedId = id
		for k, b in pairs(buttons) do b:SetSelected(k == id) end
	end

	for i, item in ipairs(ITEMS) do
		local b = UIKit.SquircleButton({
			Name = "Dock_" .. item.Id,
			Label = item.Label,
			Icon = item.Icon,
			TopColor = item.Top,
			BottomColor = item.Bot,
			Tilt = if (i % 2 == 1) then -2 else 2,
			Notification = item.Notif,
			LayoutOrder = i,
			Parent = grid,
			OnClick = function()
				if selectedId == item.Id then
					setSelected(nil); onNavigate:Fire("")
				else
					setSelected(item.Id); onNavigate:Fire(item.Id)
				end
			end,
		})
		buttons[item.Id] = b
		trove:Add(b)
	end

	-- Beveled Gold Kaiju Chance Ribbon below the 2-col grid
	local chanceWrap, chanceFace = UIKit.BevelPlate({
		Name = "KaijuChanceRibbon",
		Size = UDim2.new(1, -6, 0, 38),
		Position = UDim2.fromOffset(0, 246),
		TopColor = Color3.fromHex("#F59E0B"),
		BottomColor = Color3.fromHex("#B45309"),
		Radius = 12,
		Depth = 4,
		Parent = rail,
	})
	local crown = IconRegistry.Create("MonsterChance", UDim2.fromOffset(22, 22), UITheme.Colors.Gold)
	crown.Position = UDim2.new(0, 10, 0.5, -11)
	crown.ZIndex = 4
	crown.Parent = chanceFace
	local chanceLbl = UIKit.StrokedLabel({
		Text = "KAIJU 24%",
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(38, 0),
		Size = UDim2.new(1, -44, 1, 0),
		ZIndex = 4,
		Parent = chanceFace,
	})

	trove:Add(UIStore.OnChange("MonsterChance", function(v)
		chanceLbl.Text = string.format("KAIJU %d%%", math.floor(tonumber(v) or 0))
	end, true))

	return {
		Root = rail,
		OnNavigate = onNavigate.Event,
		SetSelected = function(_self, id: string?) setSelected(id) end,
		Destroy = function() trove:Destroy(); rail:Destroy(); chanceWrap:Destroy() end,
	}
end

return LobbyDock
