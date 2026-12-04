--!strict
local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local UIStore = require(Core:WaitForChild("UIStore"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local UIKit = require(Core:WaitForChild("UIKit"))
local SurfaceFX = require(Core:WaitForChild("SurfaceFX"))
local Trove = require(Core:WaitForChild("Trove"))
local GameBridge = require(Root:WaitForChild("GameBridge"))

local LockerView = {}

function LockerView.New(modalParent: Instance)
	local trove = Trove.New()
	local modal = UIKit.ArcadeModal({ HeaderTop = UITheme.Chrome.Stroke, HeaderBottom = Color3.fromHex('#1E1B4B'), 
		Name = "Modal_Locker",
		Title = "LOCKER // OWNED LOADOUT",
		Icon = "Locker",
		Accent = UITheme.Colors.Purple,
		MaxSize = Vector2.new(680, 480),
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
		local items = UIStore.Get("LockerItems") or {}
		if #items == 0 then
			UIKit.StrokedLabel({ Text = "No owned items yet. Visit the Shop!", TextColor3 = UITheme.Colors.SecondaryText, Size = UDim2.new(1, 0, 0, 48), Parent = list })
			return
		end
		for _, item in ipairs(items) do
			local row = UIKit.Panel({ Size = UDim2.new(1, -6, 0, 58), Accent = if item.Equipped then UITheme.Colors.SuccessGreen else UITheme.Colors.PanelBorder, Parent = list })
			local ic = IconRegistry.Create(tostring(item.Icon or "Locker"), UDim2.fromOffset(36, 36), UITheme.Colors.Purple)
			ic.Position = UDim2.new(0, 12, 0.5, -18)
			ic.Parent = row
			UIKit.StrokedLabel({
				Text = tostring(item.Name),
				Font = UITheme.Fonts.DisplayBold,
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Left,
				Position = UDim2.fromOffset(58, 8),
				Size = UDim2.new(1, -180, 0, 22),
				Parent = row,
			})
			UIKit.StrokedLabel({
				Text = tostring(item.Category or "ITEM"),
				Font = UITheme.Fonts.Body,
				TextSize = 11,
				TextColor3 = UITheme.Colors.SecondaryText,
				TextXAlignment = Enum.TextXAlignment.Left,
				Position = UDim2.fromOffset(58, 30),
				Size = UDim2.new(1, -180, 0, 18),
				Parent = row,
			})
			local btn = UIKit.BevelButton({
				Text = if item.Equipped then "EQUIPPED" else "EQUIP",
				Accent = if item.Equipped then UITheme.Colors.SuccessGreen else UITheme.Colors.Purple,
				Size = UDim2.fromOffset(108, 36),
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Parent = row,
				OnClick = function()
					GameBridge.RequestEquip(item.Id, item.Category)
					rebuild()
				end,
			})
			btn:SetDisabled(item.Equipped == true)
			rowTrove:Add(btn)

			-- Tactile glass + whisper tilt: rows read as physical objects.
			local rowAccent = if item.Equipped then UITheme.Colors.SuccessGreen else UITheme.Colors.Purple
			SurfaceFX.ApplyTactileMaterial(row, { Accent = rowAccent, Brackets = false, Conduit = false })
			rowTrove:Add(SurfaceFX.AttachTilt3D(row, { MaxRotationDeg = 2, Accent = rowAccent }))
		end
	end

	trove:Add(UIStore.OnChange("LockerItems", rebuild, true))

	-- Live equips resolve asynchronously; refresh rows on resolution so the
	-- EQUIPPED state lands without a manual reopen. Preview stays sync.
	trove:Add(UIStore.OnEvent("RequestResolved", function(payload: any)
		if type(payload) == "table" and type(payload.Key) == "string" and string.sub(payload.Key, 1, 6) == "EQUIP/" then
			rebuild()
		end
	end))

	return {
		Open = function() rebuild(); modal:Open() end,
		Close = function() modal:Close() end,
		Destroy = function() rowTrove:Destroy(); trove:Destroy() end,
	}
end

return LockerView
