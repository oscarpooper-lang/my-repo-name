--!strict
--[[
	RUN FROM MONSTERS UI v6 — Views/LobbyDock.luau
	UNMASKED-reference lobby chrome: top-center slanted tab bar, Kaiju chance
	capsule bottom-left, horror title strip along the bottom (lobby-only).
	Root owns every chrome element so ClientBootstrap can hide the set in-round.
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
	{ Id = "SHOP",        Label = "SHOP",     Icon = "Shop",        Notif = "!" },
	{ Id = "LOCKER",      Label = "LOCKER",   Icon = "Locker" },
	{ Id = "TRAILS",      Label = "TRAILS",   Icon = "RunnerTrail" },
	{ Id = "QUESTS",      Label = "QUESTS",   Icon = "Quests",      Notif = "2" },
	{ Id = "LEADERBOARD", Label = "RANKS",    Icon = "Leaderboard" },
	{ Id = "SETTINGS",    Label = "SETTINGS", Icon = "Settings" },
}

local TAB_W = 104
local TAB_COMPACT_W = 56
local TAB_H = 40
local TAB_GAP = 6

function LobbyDock.New(safeParent: Instance)
	local trove = Trove.New()
	local onNavigate = trove:Add(Instance.new("BindableEvent"))

	-- Root owns ALL lobby chrome (bootstrap toggles Root.Visible by role).
	local chrome = trove:Add(UIKit.New("Frame", {
		Name = "LobbyChrome",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = safeParent,
	}))

	-- Top-center slanted tab bar (clears the 58px Roblox topbar strip).
	local bar = UIKit.New("Frame", {
		Name = "LobbyTabBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 64),
		Size = UDim2.fromOffset(#ITEMS * TAB_W + (#ITEMS - 1) * TAB_GAP, TAB_H),
		BackgroundTransparency = 1,
		Parent = chrome,
	}, {
		UIKit.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, TAB_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	local tabTrove = Trove.New()
	trove:Add(tabTrove)
	local buttons: { [string]: UIKit.SlantedTabHandle } = {}
	local selectedId: string? = nil
	local compactBuilt: boolean? = nil

	local function setSelected(id: string?)
		selectedId = id
		for k, b in pairs(buttons) do b:SetSelected(k == id) end
	end

	local function buildTabs(compact: boolean)
		tabTrove:Clean()
		table.clear(buttons)
		local w = if compact then TAB_COMPACT_W else TAB_W
		bar.Size = UDim2.fromOffset(#ITEMS * w + (#ITEMS - 1) * TAB_GAP, TAB_H)
		for i, item in ipairs(ITEMS) do
			local b = UIKit.SlantedTab({
				Name = "Dock_" .. item.Id,
				Label = item.Label,
				Icon = item.Icon,
				Width = w,
				Height = TAB_H,
				IconOnly = compact,
				Notification = item.Notif,
				LayoutOrder = i,
				Parent = bar,
				OnClick = function()
					if selectedId == item.Id then
						setSelected(nil); onNavigate:Fire("")
					else
						setSelected(item.Id); onNavigate:Fire(item.Id)
					end
				end,
			})
			buttons[item.Id] = b
			tabTrove:Add(b)
		end
		setSelected(selectedId)
	end

	-- Kaiju chance capsule, bottom-left (lobby-only via chrome visibility).
	local capsule = UIKit.New("Frame", {
		Name = "KaijuChanceRibbon",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.fromOffset(150, 34),
		BackgroundColor3 = UITheme.Chrome.FaceBottom,
		BorderSizePixel = 0,
		Parent = chrome,
	}, { UIKit.Corner(6), UIKit.InkStroke(2, UITheme.Colors.Gold) })
	local crown = IconRegistry.Create("MonsterChance", UDim2.fromOffset(22, 22), UITheme.Colors.Gold)
	crown.Position = UDim2.new(0, 8, 0.5, -11)
	crown.ZIndex = 4
	crown.Parent = capsule
	local chanceLbl = UIKit.StrokedLabel({
		Text = "KAIJU 24%",
		Font = UITheme.Fonts.Display,
		TextSize = 14,
		TextColor3 = UITheme.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(36, 0),
		Size = UDim2.new(1, -42, 1, 0),
		ZIndex = 4,
		Parent = capsule,
	})
	trove:Add(UIStore.OnChange("MonsterChance", function(v)
		chanceLbl.Text = string.format("KAIJU %d%%", math.floor(tonumber(v) or 0))
	end, true))

	-- Horror title strip, bottom-center (desktop/tablet only — no room on phones).
	local strip = UIKit.BannerStrip({
		Title = "RUN FROM MONSTERS",
		Width = 460,
		Height = 30,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Parent = chrome,
	})

	local function applyMetrics(m: SafeZone.SafeMetrics)
		local compact = m.Breakpoint == "MOBILE"
		if compactBuilt == nil or compactBuilt ~= compact then
			compactBuilt = compact
			buildTabs(compact)
		end
		strip.Visible = not compact
	end
	applyMetrics(SafeZone.GetMetrics())
	trove:Connect(SafeZone.Changed, applyMetrics)

	return {
		Root = chrome,
		OnNavigate = onNavigate.Event,
		SetSelected = function(_self, id: string?) setSelected(id) end,
		Destroy = function() trove:Destroy() end,
	}
end

return LobbyDock
