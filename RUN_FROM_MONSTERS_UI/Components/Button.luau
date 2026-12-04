--!strict
--[[
	RUN FROM MONSTERS UI — Components/Button.luau
	Atomic spring-first interactive button (hover lift 2px at damping=0.72/freq=18,
	0.94 press scale compression, instant micro-tick, >=48px touch target support).
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local Spring = require(Core:WaitForChild("Spring"))
local Juice = require(Core:WaitForChild("Juice"))
local UISounds = require(Core:WaitForChild("UISounds"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local Trove = require(Core:WaitForChild("Trove"))

export type ButtonOptions = {
	Name: string?,
	Text: string?,
	Icon: string?,
	Accent: Color3?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	TextSize: number?,
	TouchSafe: boolean?,
	Parent: Instance?,
	OnClick: (() -> ())?,
}

export type ButtonHandle = {
	Root: TextButton,
	Label: TextLabel,
	OnActivated: RBXScriptSignal,
	SetText: (self: ButtonHandle, text: string) -> (),
	SetAccent: (self: ButtonHandle, accent: Color3) -> (),
	SetDisabled: (self: ButtonHandle, disabled: boolean) -> (),
	SetSelected: (self: ButtonHandle, selected: boolean) -> (),
	Destroy: (self: ButtonHandle) -> (),
}

local Button = {}

function Button.New(opts: ButtonOptions): ButtonHandle
	local trove = Trove.New()
	local accent = opts.Accent or UITheme.Tokens.Runner.Accent
	local activated = trove:Add(Instance.new("BindableEvent"))
	local disabled = false
	local selected = false

	local btn = Instance.new("TextButton")
	btn.Name = opts.Name or "AtomicButton"
	btn.Size = opts.Size or UDim2.fromOffset(180, 48)
	btn.Position = opts.Position or UDim2.fromOffset(0, 0)
	btn.AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0)
	btn.BackgroundColor3 = UITheme.Tokens.Surface.Elevated
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.Parent = opts.Parent
	trove:Add(btn)

	if opts.TouchSafe then
		SafeZone.EnforceTouchTarget(btn, UITheme.Layout.TouchTargetMin)
	end

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, UITheme.Tokens.Radius.Medium)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = UITheme.Tokens.Stroke.Medium
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = btn

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, accent:Lerp(UITheme.Tokens.Surface.Elevated, 0.72)),
		ColorSequenceKeypoint.new(1, UITheme.Tokens.Surface.Panel),
	})
	grad.Parent = btn

	local textOffset = 10
	if opts.Icon then
		local ic = IconRegistry.Create(opts.Icon, UDim2.fromOffset(22, 22), accent)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 12, 0.5, 0)
		ic.Parent = btn
		textOffset = 40
	end

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.BackgroundTransparency = 1
	lbl.Position = UDim2.fromOffset(textOffset, 0)
	lbl.Size = UDim2.new(1, -(textOffset + 10), 1, 0)
	lbl.Font = UITheme.Fonts.Header
	lbl.Text = opts.Text or ""
	lbl.TextSize = opts.TextSize or UITheme.Tokens.Typography.Body
	lbl.TextColor3 = UITheme.Tokens.Text.Primary
	lbl.TextStrokeColor3 = UITheme.Tokens.Surface.Outline
	lbl.TextStrokeTransparency = 0.25
	lbl.TextXAlignment = if opts.Icon then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	lbl.Parent = btn

	local detachSpring = Juice.AttachSpringButton(btn, btn, {
		HoverLiftPx = UITheme.Springs.HoverLiftPx,
		PressScale = UITheme.Springs.PressScale,
	})
	trove:Add(detachSpring)

	trove:Connect(btn.Activated, function()
		if disabled then
			UISounds.Play("Error")
			return
		end
		Juice.Ripple(btn, accent)
		activated:Fire()
		if opts.OnClick then
			opts.OnClick()
		end
	end)

	local handle: ButtonHandle = {
		Root = btn,
		Label = lbl,
		OnActivated = activated.Event,
		SetText = function(_self, text: string)
			lbl.Text = text
		end,
		SetAccent = function(_self, col: Color3)
			accent = col
			stroke.Color = col
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, col:Lerp(UITheme.Tokens.Surface.Elevated, 0.72)),
				ColorSequenceKeypoint.new(1, UITheme.Tokens.Surface.Panel),
			})
		end,
		SetDisabled = function(_self, d: boolean)
			disabled = d
			btn.Active = not d
			btn.BackgroundTransparency = if d then 0.45 else 0
			lbl.TextTransparency = if d then 0.5 else 0
		end,
		SetSelected = function(_self, sel: boolean)
			selected = sel
			stroke.Thickness = if selected then UITheme.Tokens.Stroke.Thick else UITheme.Tokens.Stroke.Medium
			Spring.Target(stroke, Spring.Presets.Hover.Damping, Spring.Presets.Hover.Frequency, {
				Color = if selected then Color3.new(1, 1, 1) else accent,
			})
		end,
		Destroy = function()
			trove:Destroy()
		end,
	}
	return handle
end

return Button
