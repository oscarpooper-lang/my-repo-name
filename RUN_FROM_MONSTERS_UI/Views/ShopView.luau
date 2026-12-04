--!strict
--[[
	RUN FROM MONSTERS UI v2 — Views/ShopView.luau
	Clean 2-column Shop Modal with category tabs, atlas/placeholder icons, and safe purchases.
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local UIStore = require(Core:WaitForChild("UIStore"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local UIKit = require(Core:WaitForChild("UIKit"))
local SurfaceFX = require(Core:WaitForChild("SurfaceFX"))
local Trove = require(Core:WaitForChild("Trove"))
local GameBridge = require(Root:WaitForChild("GameBridge"))
local Marketplace = require(Root:WaitForChild("Controllers"):WaitForChild("MarketplaceController"))

local ShopView = {}
local TABS = { "MONSTERS", "RUNNER TRAILS", "DODGE FX", "PUNCH VFX", "EMOTES", "GAMEPASSES" }

function ShopView.New(modalParent: Instance)
	local trove = Trove.New()
	local modal = UIKit.ArcadeModal({ HeaderTop = UITheme.Chrome.Stroke, HeaderBottom = Color3.fromHex('#1E1B4B'), 
		Name = "Modal_Shop",
		Title = "TOKYO ARSENAL // SHOP",
		Icon = "Shop",
		Accent = UITheme.Colors.RunnerCyan,
		MaxSize = Vector2.new(860, 560),
		Parent = modalParent,
	})
	trove:Add(modal)

	-- Tabs Bar
	local tabBar = UIKit.New("ScrollingFrame", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 2,
		ScrollingDirection = Enum.ScrollingDirection.X,
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		CanvasSize = UDim2.fromOffset(0, 0),
		Parent = modal.Content,
	}, { UIKit.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }) })

	local grid = UIKit.New("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(0.62, -8, 1, -46),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = 4,
		Parent = modal.Content,
	}, {
		UIKit.New("UIGridLayout", { CellSize = UDim2.fromOffset(152, 146), CellPadding = UDim2.fromOffset(8, 8) }),
	})

	local inspector = UIKit.Panel({
		Name = "Inspector",
		Position = UDim2.new(0.62, 4, 0, 46),
		Size = UDim2.new(0.38, -4, 1, -46),
		Accent = UITheme.Colors.PanelBorder,
		Parent = modal.Content,
	})
	UIKit.Padding(12).Parent = inspector

	local inspIconHolder = UIKit.New("Frame", {
		Size = UDim2.fromOffset(76, 76),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		BackgroundTransparency = 1,
		Parent = inspector,
	})
	local inspName = UIKit.StrokedLabel({
		Text = "SELECT AN ITEM",
		Font = UITheme.Fonts.DisplayBold,
		TextSize = 16,
		Position = UDim2.fromOffset(0, 94),
		Size = UDim2.new(1, 0, 0, 24),
		Parent = inspector,
	})
	local inspDesc = UIKit.StrokedLabel({
		Text = "Browse Monsters, Runner Trails, Dodge FX, and Gamepasses.",
		Font = UITheme.Fonts.Regular,
		TextSize = 12,
		TextColor3 = UITheme.Colors.SecondaryText,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(0, 124),
		Size = UDim2.new(1, 0, 1, -210),
		Parent = inspector,
	})
	local statusLabel = UIKit.StrokedLabel({
		Text = "",
		Font = UITheme.Fonts.Header,
		TextSize = 12,
		TextColor3 = UITheme.Colors.Gold,
		Position = UDim2.new(0, 0, 1, -78),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = inspector,
	})

	local selectedTab = "MONSTERS"
	local selectedItem: any = nil
	local actionBtn = UIKit.BevelButton({
		Text = "BUY",
		Icon = "Coin",
		Accent = UITheme.Colors.Gold,
		Size = UDim2.new(1, 0, 0, 44),
		Position = UDim2.new(0, 0, 1, -48),
		Parent = inspector,
	})
	trove:Add(actionBtn)

	local tabButtons: { [string]: UIKit.BevelButtonHandle } = {}
	local cardTrove = Trove.New()

	local function refreshInspector()
		for _, c in ipairs(inspIconHolder:GetChildren()) do c:Destroy() end
		if not selectedItem then
			actionBtn:SetDisabled(true)
			return
		end
		local rarCol = UITheme.GetRarityColor(selectedItem.Rarity or "Common")
		IconRegistry.Create(tostring(selectedItem.Icon or "Crate"), UDim2.fromScale(1, 1), rarCol).Parent = inspIconHolder
		inspName.Text = tostring(selectedItem.Name)
		inspName.TextColor3 = rarCol
		inspDesc.Text = tostring(selectedItem.Description or "")
		actionBtn:SetDisabled(false)
		if selectedItem.Equipped then
			actionBtn:SetText("EQUIPPED")
			actionBtn:SetDisabled(true)
		elseif selectedItem.Owned then
			actionBtn:SetText("EQUIP")
		elseif selectedItem.ProductKind then
			local priceLabel = Marketplace.GetFormattedPrice(selectedItem.ProductKind, selectedItem.ProductId, "UNLOCK PASS")
			actionBtn:SetText("UNLOCK — " .. priceLabel)
		else
			actionBtn:SetText("BUY — " .. UITheme.FormatNumber(selectedItem.Price or 0))
		end
	end

	local function rebuildGrid()
		cardTrove:Clean()
		for _, c in ipairs(grid:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end
		local catalog = UIStore.Get("ShopCatalog") or {}
		local first: any = nil
		for _, item in ipairs(catalog) do
			if item.Category == selectedTab then
				if not first then first = item end
				local rarCol = UITheme.GetRarityColor(item.Rarity or "Common")
				local card = UIKit.New("TextButton", {
					BackgroundColor3 = UITheme.Colors.PanelElevated,
					BorderSizePixel = 0,
					AutoButtonColor = false,
					Text = "",
					Parent = grid,
				}, { UIKit.Corner(6), UIKit.InkStroke(2.5, rarCol) })

				local ic = IconRegistry.Create(tostring(item.Icon or "Crate"), UDim2.fromOffset(56, 56), rarCol)
				ic.AnchorPoint = Vector2.new(0.5, 0)
				ic.Position = UDim2.new(0.5, 0, 0, 12)
				ic.Parent = card

				UIKit.StrokedLabel({
					Text = tostring(item.Name),
					Font = UITheme.Fonts.Header,
					TextSize = 11,
					TextWrapped = true,
					Position = UDim2.fromOffset(6, 74),
					Size = UDim2.new(1, -12, 0, 32),
					Parent = card,
				})
				UIKit.StrokedLabel({
					Text = if item.Equipped then "EQUIPPED" elseif item.Owned then "OWNED" else (UITheme.FormatNumber(item.Price or 0) .. " C"),
					Font = UITheme.Fonts.DisplayBold,
					TextSize = 11,
					TextColor3 = if item.Owned then UITheme.Colors.SuccessGreen else UITheme.Colors.Gold,
					Position = UDim2.new(0, 6, 1, -26),
					Size = UDim2.new(1, -12, 0, 20),
					Parent = card,
				})

				-- Tactile glass + hover tilt: cards read as physical objects.
				SurfaceFX.ApplyTactileMaterial(card, { Accent = rarCol, Brackets = false, Conduit = false })
				cardTrove:Add(SurfaceFX.AttachTilt3D(card, { MaxRotationDeg = 6, Accent = rarCol }))

				cardTrove:Connect(card.Activated, function()
					selectedItem = item
					statusLabel.Text = ""
					refreshInspector()
				end)
			end
		end
		selectedItem = first
		refreshInspector()
	end

	for _, tabName in ipairs(TABS) do
		local tb = UIKit.BevelButton({
			Text = tabName,
			Accent = UITheme.Colors.RunnerCyan,
			Size = UDim2.fromOffset(124, 34),
			TextSize = 11,
			Parent = tabBar,
			OnClick = function()
				selectedTab = tabName
				for k, b in pairs(tabButtons) do b:SetSelected(k == tabName) end
				rebuildGrid()
			end,
		})
		tabButtons[tabName] = tb
		trove:Add(tb)
	end
	tabButtons["MONSTERS"]:SetSelected(true)

	-- Live requests resolve asynchronously (GameBridge.invokeTracked): the
	-- call above returns while its ledger entry is still PENDING. Freeze
	-- the inspector on this item meanwhile (no rebuild, no re-clicks) and
	-- let the listeners below finish the job exactly once per resolution.
	-- Preview/handler calls resolve synchronously and keep the legacy path.
	local pendingKey: string? = nil

	local function ledgerPending(key: string): boolean
		local snap = UIStore.Get("PendingRequests")
		return type(snap) == "table" and type(snap[key]) == "table" and snap[key].Status == "PENDING"
	end

	local function trackPending(key: string)
		pendingKey = key
		actionBtn:SetDisabled(true)
	end

	trove:Add(UIStore.OnEvent("RequestResolved", function(payload: any)
		if type(payload) ~= "table" or payload.Key ~= pendingKey then return end
		statusLabel.Text = tostring(payload.Message or "")
		pendingKey = nil
		rebuildGrid()
	end))
	trove:Add(UIStore.OnEvent("RequestTimedOut", function(payload: any)
		if type(payload) ~= "table" or payload.Key ~= pendingKey then return end
		statusLabel.Text = "Still waiting on the server... (nothing is charged until it confirms)"
	end))

	trove:Connect(actionBtn.OnActivated, function()
		if not selectedItem then return end
		if pendingKey ~= nil then return end
		if selectedItem.Owned then
			local key = "EQUIP/" .. tostring(selectedItem.Category) .. "/" .. tostring(selectedItem.Id)
			local res = GameBridge.RequestEquip(selectedItem.Id, selectedItem.Category)
			statusLabel.Text = res.Message or ""
			if ledgerPending(key) then trackPending(key) return end
		elseif selectedItem.ProductKind and not GameBridge.IsPreview then
			local _, msg = Marketplace.Prompt(selectedItem.ProductKind, selectedItem.ProductId)
			statusLabel.Text = msg
		else
			local key = "PURCHASE/" .. tostring(selectedItem.Id)
			local res = GameBridge.RequestPurchase(selectedItem.Id)
			statusLabel.Text = res.Message or ""
			if ledgerPending(key) then trackPending(key) return end
		end
		rebuildGrid()
	end)

	trove:Add(UIStore.OnChange("ShopCatalog", rebuildGrid, true))

	return {
		Open = function(_self, tab: string?)
			if tab and tabButtons[tab] then
				selectedTab = tab
				for k, b in pairs(tabButtons) do b:SetSelected(k == tab) end
			end
			rebuildGrid()
			modal:Open()
		end,
		Close = function() modal:Close() end,
		Destroy = function() cardTrove:Destroy(); trove:Destroy() end,
	}
end

return ShopView
