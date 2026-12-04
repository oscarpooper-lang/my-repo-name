--!strict
local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local UIStore = require(Core:WaitForChild("UIStore"))
local UIKit = require(Core:WaitForChild("UIKit"))
local SurfaceFX = require(Core:WaitForChild("SurfaceFX"))
local Trove = require(Core:WaitForChild("Trove"))
local GameBridge = require(Root:WaitForChild("GameBridge"))

local LobbyDataView = {}

function LobbyDataView.New(modalParent: Instance, kind: "QUESTS" | "LEADERBOARD")
	local trove = Trove.New()
	local isQuests = kind == "QUESTS"
	local modal = UIKit.ArcadeModal({ HeaderTop = UITheme.Chrome.Stroke, HeaderBottom = Color3.fromHex('#1E1B4B'), 
		Name = "Modal_" .. kind,
		Title = if isQuests then "DAILY QUESTS" else "GLOBAL LEADERBOARD",
		Icon = if isQuests then "Quests" else "Leaderboard",
		Accent = if isQuests then UITheme.Colors.Gold else UITheme.Colors.Purple,
		MaxSize = Vector2.new(640, 480),
		Parent = modalParent,
	})
	trove:Add(modal)

	local list = UIKit.New("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 4,
		Parent = modal.Content,
	}, { UIKit.New("UIListLayout", { Padding = UDim.new(0, 8) }) })

	local rowTrove = Trove.New()
	local function rebuild()
		rowTrove:Clean()
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end

		if isQuests then
			local quests = UIStore.Get("Quests") or {}
			for _, q in ipairs(quests) do
				local done = (q.Progress or 0) >= (q.Goal or 1)
				local row = UIKit.Panel({ Size = UDim2.new(1, -6, 0, 68), Accent = if done then UITheme.Colors.Gold else UITheme.Colors.PanelBorder, Parent = list })
				UIKit.StrokedLabel({
					Text = tostring(q.Name),
					Font = UITheme.Fonts.Header,
					TextSize = 13,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(14, 10),
					Size = UDim2.new(1, -150, 0, 20),
					Parent = row,
				})
				local m = UIKit.TrailingMeter(UDim2.new(1, -160, 0, 10), UITheme.Colors.Gold, row)
				m.Root.Position = UDim2.fromOffset(14, 36)
				m:SetValue((q.Progress or 0) / math.max(1, q.Goal or 1), true)
				UIKit.StrokedLabel({
					Text = string.format("%d / %d", q.Progress or 0, q.Goal or 1),
					Font = UITheme.Fonts.Mono,
					TextSize = 10,
					TextColor3 = UITheme.Colors.SecondaryText,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(14, 50),
					Size = UDim2.fromOffset(120, 14),
					Parent = row,
				})
				local btn = UIKit.BevelButton({
					Text = if q.Claimed then "CLAIMED" elseif done then ("+" .. tostring(q.Reward or 0) .. " C") else "IN PROGRESS",
					Accent = if done and not q.Claimed then UITheme.Colors.SuccessGreen else UITheme.Colors.PanelBorder,
					Size = UDim2.fromOffset(118, 36),
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -12, 0.5, 0),
					Parent = row,
					OnClick = function()
						GameBridge.RequestClaimQuest(q.Id)
						rebuild()
					end,
				})
				btn:SetDisabled(q.Claimed or not done)
				rowTrove:Add(btn)
				SurfaceFX.ApplyTactileMaterial(row, { Accent = UITheme.Colors.Gold, Brackets = false, Conduit = false })
				rowTrove:Add(SurfaceFX.AttachTilt3D(row, { MaxRotationDeg = 2, Accent = UITheme.Colors.Gold }))
			end
		else
			local entries = UIStore.Get("Leaderboard") or {}
			for i, e in ipairs(entries) do
				local col = if i == 1 then UITheme.Colors.Gold elseif i == 2 then UITheme.Colors.NeutralSilver elseif i == 3 then UITheme.Colors.DangerOrange else UITheme.Colors.PanelBorder
				local row = UIKit.Panel({ Size = UDim2.new(1, -6, 0, 48), Accent = col, Parent = list })
				UIKit.StrokedLabel({
					Text = tostring(e.Label or ("#" .. i)),
					Font = UITheme.Fonts.DisplayBold,
					TextSize = 15,
					TextColor3 = col,
					Position = UDim2.fromOffset(12, 0),
					Size = UDim2.fromOffset(44, 48),
					Parent = row,
				})
				UIKit.StrokedLabel({
					Text = tostring(e.Name),
					Font = UITheme.Fonts.Header,
					TextSize = 14,
					TextXAlignment = Enum.TextXAlignment.Left,
					Position = UDim2.fromOffset(62, 0),
					Size = UDim2.new(1, -190, 1, 0),
					Parent = row,
				})
				UIKit.StrokedLabel({
					Text = tostring(e.Value),
					Font = UITheme.Fonts.DisplayBold,
					TextSize = 13,
					TextColor3 = UITheme.Colors.Gold,
					TextXAlignment = Enum.TextXAlignment.Right,
					Position = UDim2.new(1, -126, 0, 0),
					Size = UDim2.fromOffset(114, 48),
					Parent = row,
				})
				SurfaceFX.ApplyTactileMaterial(row, { Accent = col, Brackets = false, Conduit = false })
				rowTrove:Add(SurfaceFX.AttachTilt3D(row, { MaxRotationDeg = 2, Accent = col }))
			end
		end
	end

	trove:Add(UIStore.OnChange(if isQuests then "Quests" else "Leaderboard", rebuild, true))

	-- Live claims resolve asynchronously; refresh quest rows on resolution
	-- so the CLAIMED state lands without a manual reopen. Preview stays sync.
	if isQuests then
		trove:Add(UIStore.OnEvent("RequestResolved", function(payload: any)
			if type(payload) == "table" and type(payload.Key) == "string" and string.sub(payload.Key, 1, 6) == "CLAIM/" then
				rebuild()
			end
		end))
	end

	return {
		Open = function() rebuild(); modal:Open() end,
		Close = function() modal:Close() end,
		Destroy = function() rowTrove:Destroy(); trove:Destroy() end,
	}
end

return LobbyDataView
