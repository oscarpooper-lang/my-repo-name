--!strict
--[[
	RUN FROM MONSTERS UI — Components/Modal.luau
	Atomic spring-animated modal with 35ms staggered child reveal cascade and scrim backdrop.
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local Spring = require(Core:WaitForChild("Spring"))
local Juice = require(Core:WaitForChild("Juice"))
local UISounds = require(Core:WaitForChild("UISounds"))
local Trove = require(Core:WaitForChild("Trove"))

export type ModalOptions = {
	Name: string?,
	Title: string,
	Accent: Color3?,
	MaxSize: Vector2?,
	Parent: Instance,
	OnClose: (() -> ())?,
}

export type ModalHandle = {
	Backdrop: TextButton,
	Panel: Frame,
	Content: Frame,
	Open: (self: ModalHandle) -> (),
	Close: (self: ModalHandle) -> (),
	SetTitle: (self: ModalHandle, title: string) -> (),
	Destroy: (self: ModalHandle) -> (),
}

local Modal = {}

function Modal.New(opts: ModalOptions): ModalHandle
	local trove = Trove.New()
	local accent = opts.Accent or UITheme.Tokens.Runner.Accent
	local maxSize = opts.MaxSize or Vector2.new(640, 480)

	local backdrop = Instance.new("TextButton")
	backdrop.Name = opts.Name or "AtomicModal"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = UITheme.Tokens.Shadow.Color
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.Parent = opts.Parent
	trove:Add(backdrop)

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(maxSize.X, maxSize.Y)
	panel.BackgroundColor3 = UITheme.Tokens.Surface.Panel
	panel.BorderSizePixel = 0
	panel.Parent = backdrop

	local constraint = Instance.new("UISizeConstraint")
	constraint.MaxSize = maxSize
	constraint.Parent = panel

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, UITheme.Tokens.Radius.Large)
	corner.Parent = panel

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = UITheme.Tokens.Stroke.Medium
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = panel

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = panel

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 48)
	header.BackgroundColor3 = UITheme.Tokens.Surface.Elevated
	header.BorderSizePixel = 0
	header.Parent = panel
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0, UITheme.Tokens.Radius.Large)
	hc.Parent = header

	local titleLbl = Instance.new("TextLabel")
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(16, 0)
	titleLbl.Size = UDim2.new(1, -64, 1, 0)
	titleLbl.Font = UITheme.Fonts.Display
	titleLbl.Text = opts.Title
	titleLbl.TextSize = 20
	titleLbl.TextColor3 = UITheme.Tokens.Text.Primary
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "Close"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(32, 32)
	closeBtn.BackgroundColor3 = UITheme.Tokens.Danger.Pulse
	closeBtn.BorderSizePixel = 0
	closeBtn.AutoButtonColor = false
	closeBtn.Font = UITheme.Fonts.DisplayBold
	closeBtn.Text = "X"
	closeBtn.TextSize = 14
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Parent = header
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(0, 8)
	cc.Parent = closeBtn
	trove:Add(Juice.AttachSpringButton(closeBtn, closeBtn, { HoverLiftPx = 1 }))

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(14, 58)
	content.Size = UDim2.new(1, -28, 1, -72)
	content.BackgroundTransparency = 1
	content.Parent = panel

	local function closeModal()
		if not backdrop.Visible then return end
		UISounds.Play("Close")
		backdrop.Visible = false
		if opts.OnClose then opts.OnClose() end
	end

	trove:Connect(closeBtn.Activated, closeModal)
	trove:Connect(backdrop.Activated, closeModal)

	return {
		Backdrop = backdrop,
		Panel = panel,
		Content = content,
		Open = function()
			UISounds.Play("Open")
			backdrop.Visible = true
			scale.Scale = 0.88
			Spring.Target(scale, Spring.Presets.Modal.Damping, Spring.Presets.Modal.Frequency, { Scale = 1 })
			local children: { GuiObject } = {}
			for _, c in ipairs(content:GetChildren()) do
				if c:IsA("GuiObject") then
					table.insert(children, c)
				end
			end
			if #children > 0 then
				Juice.CascadeIn(children, UITheme.Springs.CascadeStep)
			end
		end,
		Close = function()
			closeModal()
		end,
		SetTitle = function(_self, t: string)
			titleLbl.Text = t
		end,
		Destroy = function()
			trove:Destroy()
		end,
	}
end

return Modal
