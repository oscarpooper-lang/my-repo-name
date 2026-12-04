--!strict
--[[
	RUN FROM MONSTERS UI v2 — Core/UIBuilder.luau
	Declarative UI primitives (Panel, Button, Meter, Modal, Toggle, Slider, Segmented).
	Zero heavy ViewportFrames on HUDs; crisp 2D cyber-arcade polish with atlas + placeholder icons.
]]

local UserInputService = game:GetService("UserInputService")
local UITheme = require(script.Parent:WaitForChild("UITheme"))
local UIAnimator = require(script.Parent:WaitForChild("UIAnimator"))
local IconRegistry = require(script.Parent:WaitForChild("IconRegistry"))
local Trove = require(script.Parent:WaitForChild("Trove"))

local UI = {}

--// DECLARATIVE INSTANCE FACTORY --------------------------------------------
function UI.New(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	if props then
		local parent = props.Parent
		for k, v in pairs(props) do
			if k ~= "Parent" then
				(inst :: any)[k] = v
			end
		end
		if parent then
			inst.Parent = parent
		end
	end
	if children then
		for _, child in ipairs(children) do
			child.Parent = inst
		end
	end
	return inst
end

function UI.Corner(radius: number): UICorner
	return UI.New("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function UI.Stroke(color: Color3, thickness: number?, transparency: number?): UIStroke
	return UI.New("UIStroke", {
		Color = color,
		Thickness = thickness or 1.5,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function UI.Padding(top: number, right: number?, bottom: number?, left: number?): UIPadding
	local r = right or top
	local b = bottom or top
	local l = left or r
	return UI.New("UIPadding", {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, r),
		PaddingBottom = UDim.new(0, b),
		PaddingLeft = UDim.new(0, l),
	})
end

function UI.Label(props: { [string]: any }): TextLabel
	local defaults: { [string]: any } = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = UITheme.Fonts.Header,
		TextSize = 14,
		TextColor3 = UITheme.Colors.PrimaryText,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	}
	for k, v in pairs(props) do
		defaults[k] = v
	end
	return UI.New("TextLabel", defaults)
end

--// PANEL -------------------------------------------------------------------
function UI.Panel(opts: {
	Name: string?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Accent: Color3?,
	Radius: number?,
	Parent: Instance?,
	Children: { Instance }?,
}): Frame
	local accent = opts.Accent or UITheme.Colors.PanelBorder
	local panel = UI.New("Frame", {
		Name = opts.Name or "Panel",
		Size = opts.Size or UDim2.fromOffset(300, 180),
		Position = opts.Position or UDim2.fromScale(0, 0),
		AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		BackgroundColor3 = UITheme.Colors.Panel,
		BackgroundTransparency = 0.06,
		BorderSizePixel = 0,
		Parent = opts.Parent,
	}, {
		UI.Corner(opts.Radius or 10),
		UI.Stroke(accent, 1.5, 0.25),
		UI.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHex("#131A2B")),
				ColorSequenceKeypoint.new(1, Color3.fromHex("#090D16")),
			}),
		}),
	})
	if opts.Children then
		for _, child in ipairs(opts.Children) do
			child.Parent = panel
		end
	end
	return panel
end

--// BUTTON ------------------------------------------------------------------
export type ButtonHandle = {
	Root: TextButton,
	Label: TextLabel,
	Stroke: UIStroke,
	AccentBar: Frame,
	SetText: (self: ButtonHandle, text: string) -> (),
	SetSelected: (self: ButtonHandle, selected: boolean) -> (),
	SetDisabled: (self: ButtonHandle, disabled: boolean) -> (),
	OnActivated: RBXScriptSignal,
	Destroy: (self: ButtonHandle) -> (),
}

function UI.Button(opts: {
	Name: string?,
	Text: string?,
	Icon: string?,
	Accent: Color3?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	TextSize: number?,
	LayoutOrder: number?,
	Parent: Instance?,
	OnClick: (() -> ())?,
}): ButtonHandle
	local accent = opts.Accent or UITheme.Colors.RunnerCyan
	local trove = Trove.New()
	local disabled = false
	local selected = false

	local btn = UI.New("TextButton", {
		Name = opts.Name or "Button",
		Size = opts.Size or UDim2.fromOffset(140, 44),
		Position = opts.Position or UDim2.fromScale(0, 0),
		AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		LayoutOrder = opts.LayoutOrder or 0,
		BackgroundColor3 = UITheme.Colors.PanelElevated,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Parent = opts.Parent,
	})
	UI.Corner(8).Parent = btn
	local stroke = UI.Stroke(accent, 1.5, 0.4)
	stroke.Parent = btn

	local accentBar = UI.New("Frame", {
		Name = "AccentBar",
		Size = UDim2.new(0, 3, 0.65, 0),
		Position = UDim2.new(0, 4, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Parent = btn,
	}, { UI.Corner(2) })

	local hasIcon = opts.Icon ~= nil and opts.Icon ~= ""
	local hasText = opts.Text ~= nil and opts.Text ~= ""

	if hasIcon then
		local iconSize = if hasText then UDim2.fromOffset(26, 26) else UDim2.fromOffset(28, 28)
		local iconFrame = IconRegistry.Create(opts.Icon :: string, iconSize, accent)
		iconFrame.AnchorPoint = Vector2.new(if hasText then 0 else 0.5, 0.5)
		iconFrame.Position = if hasText then UDim2.new(0, 14, 0.5, 0) else UDim2.fromScale(0.5, 0.5)
		iconFrame.Parent = btn
	end

	local label = UI.Label({
		Name = "Label",
		Text = opts.Text or "",
		Font = UITheme.Fonts.Header,
		TextSize = opts.TextSize or 13,
		TextColor3 = UITheme.Colors.PrimaryText,
		TextXAlignment = if hasIcon then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		Position = if hasIcon then UDim2.new(0, 48, 0, 0) else UDim2.fromScale(0, 0),
		Size = if hasIcon then UDim2.new(1, -56, 1, 0) else UDim2.fromScale(1, 1),
		Parent = btn,
	})

	local scale = UI.New("UIScale", { Scale = 1, Parent = btn })
	local activated = trove:Add(Instance.new("BindableEvent"))

	local function refreshVisual(hovered: boolean)
		if disabled then
			btn.BackgroundColor3 = Color3.fromHex("#10141F")
			stroke.Transparency = 0.75
			label.TextColor3 = UITheme.Colors.MutedText
			return
		end
		label.TextColor3 = UITheme.Colors.PrimaryText
		if selected then
			UIAnimator.Play(btn, UITheme.Motion.Hover, { BackgroundColor3 = accent:Lerp(UITheme.Colors.Panel, 0.72) }, "bg")
			UIAnimator.Play(stroke, UITheme.Motion.Hover, { Transparency = 0 }, "stroke")
		elseif hovered then
			UIAnimator.Play(btn, UITheme.Motion.Hover, { BackgroundColor3 = accent:Lerp(UITheme.Colors.PanelElevated, 0.82) }, "bg")
			UIAnimator.Play(stroke, UITheme.Motion.Hover, { Transparency = 0.1 }, "stroke")
		else
			UIAnimator.Play(btn, UITheme.Motion.Hover, { BackgroundColor3 = UITheme.Colors.PanelElevated }, "bg")
			UIAnimator.Play(stroke, UITheme.Motion.Hover, { Transparency = 0.45 }, "stroke")
		end
	end

	trove:Connect(btn.MouseEnter, function()
		if not disabled then
			refreshVisual(true)
			UIAnimator.Play(scale, UITheme.Motion.Hover, { Scale = 1.02 }, "scale")
		end
	end)
	trove:Connect(btn.MouseLeave, function()
		refreshVisual(false)
		UIAnimator.Play(scale, UITheme.Motion.Hover, { Scale = 1 }, "scale")
	end)
	trove:Connect(btn.MouseButton1Down, function()
		if not disabled then
			UIAnimator.Play(scale, UITheme.Motion.Press, { Scale = 0.96 }, "scale")
		end
	end)
	trove:Connect(btn.MouseButton1Up, function()
		if not disabled then
			UIAnimator.Play(scale, UITheme.Motion.Rebound, { Scale = 1 }, "scale")
		end
	end)
	trove:Connect(btn.Activated, function()
		if disabled then
			return
		end
		activated:Fire()
		if opts.OnClick then
			opts.OnClick()
		end
	end)

	local handle: ButtonHandle = {
		Root = btn,
		Label = label,
		Stroke = stroke,
		AccentBar = accentBar,
		OnActivated = activated.Event,
		SetText = function(_self, text: string)
			label.Text = text
		end,
		SetSelected = function(_self, v: boolean)
			selected = v
			refreshVisual(false)
		end,
		SetDisabled = function(_self, v: boolean)
			disabled = v
			refreshVisual(false)
		end,
		Destroy = function(_self)
			trove:Destroy()
			btn:Destroy()
		end,
	}
	return handle
end

--// METER -------------------------------------------------------------------
export type MeterHandle = {
	Root: Frame,
	Fill: Frame,
	SetValue: (self: MeterHandle, fraction: number, instant: boolean?) -> (),
	SetColor: (self: MeterHandle, color: Color3) -> (),
	Destroy: (self: MeterHandle) -> (),
}

function UI.Meter(size: UDim2, color: Color3, parent: Instance?): MeterHandle
	local root = UI.New("Frame", {
		Name = "Meter",
		Size = size,
		BackgroundColor3 = UITheme.Colors.TrackDark,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = parent,
	}, {
		UI.Corner(5),
		UI.Stroke(UITheme.Colors.PanelBorder, 1, 0.3),
	})

	local fill = UI.New("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = root,
	}, { UI.Corner(5) })

	-- Idempotency cache: ticking callers (spectator telemetry, HUD meters) must
	-- not churn a fresh TweenService tween for an unchanged value.
	local lastVal = 0
	local lastColor = color

	return {
		Root = root,
		Fill = fill,
		SetValue = function(_self, fraction: number, instant: boolean?)
			if not fill.Parent then
				return
			end
			local f = math.clamp(fraction, 0, 1)
			if math.abs(f - lastVal) < 0.0015 then
				return
			end
			lastVal = f
			local target = UDim2.fromScale(f, 1)
			if instant then
				fill.Size = target
			else
				UIAnimator.Play(fill, UITheme.Motion.Meter, { Size = target }, "fill")
			end
		end,
		SetColor = function(_self, c: Color3)
			if c == lastColor or not fill.Parent then
				return
			end
			lastColor = c
			fill.BackgroundColor3 = c
		end,
		Destroy = function(_self)
			root:Destroy()
		end,
	}
end

--// MODAL -------------------------------------------------------------------
export type ModalHandle = {
	Backdrop: TextButton,
	Panel: Frame,
	Content: Frame,
	IsOpen: boolean,
	Open: (self: ModalHandle) -> (),
	Close: (self: ModalHandle) -> (),
	OnClosed: RBXScriptSignal,
	Destroy: (self: ModalHandle) -> (),
}

function UI.Modal(opts: {
	Name: string,
	Title: string,
	Icon: string?,
	Accent: Color3,
	MaxSize: Vector2,
	Parent: Instance,
}): ModalHandle
	local trove = Trove.New()
	local closed = trove:Add(Instance.new("BindableEvent"))

	local backdrop = UI.New("TextButton", {
		Name = opts.Name,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UITheme.Colors.Shadow,
		BackgroundTransparency = 0.42,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		Parent = opts.Parent,
	})

	local panel = UI.Panel({
		Name = "ModalPanel",
		Size = UDim2.fromScale(0.92, 0.88),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Accent = opts.Accent,
		Radius = 12,
		Parent = backdrop,
	})
	UI.New("UISizeConstraint", {
		MaxSize = opts.MaxSize,
		MinSize = Vector2.new(300, 260),
		Parent = panel,
	})
	local scale = UI.New("UIScale", { Scale = 1, Parent = panel })

	-- Header bar
	local header = UI.New("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundColor3 = UITheme.Colors.PanelElevated,
		BorderSizePixel = 0,
		Parent = panel,
	}, { UI.Corner(12) })

	if opts.Icon then
		local ic = IconRegistry.Create(opts.Icon, UDim2.fromOffset(28, 28), opts.Accent)
		ic.Position = UDim2.new(0, 14, 0.5, -14)
		ic.Parent = header
	end

	UI.Label({
		Text = opts.Title,
		Font = UITheme.Fonts.DisplayBold,
		TextSize = 18,
		TextColor3 = UITheme.Colors.PrimaryText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.new(0, if opts.Icon then 50 else 16, 0, 0),
		Size = UDim2.new(1, -110, 1, 0),
		Parent = header,
	})

	local closeBtn = UI.Button({
		Name = "CloseBtn",
		Icon = "Close",
		Accent = UITheme.Colors.MonsterCrimson,
		Size = UDim2.fromOffset(36, 36),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Parent = header,
	})

	local content = UI.New("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(12, 60),
		Size = UDim2.new(1, -24, 1, -72),
		BackgroundTransparency = 1,
		Parent = panel,
	})

	local handle: ModalHandle = {
		Backdrop = backdrop,
		Panel = panel,
		Content = content,
		IsOpen = false,
		OnClosed = closed.Event,
		Open = function(self)
			if self.IsOpen then return end
			self.IsOpen = true
			backdrop.Visible = true
			scale.Scale = 0.94
			UIAnimator.Play(scale, UITheme.Motion.ModalIn, { Scale = 1 }, "modal")
		end,
		Close = function(self)
			if not self.IsOpen then return end
			self.IsOpen = false
			backdrop.Visible = false
			closed:Fire()
		end,
		Destroy = function(self)
			closeBtn:Destroy()
			trove:Destroy()
			backdrop:Destroy()
		end,
	}

	trove:Connect(closeBtn.OnActivated, function() handle:Close() end)
	trove:Connect(backdrop.Activated, function() handle:Close() end)
	trove:Connect(UserInputService.InputBegan, function(input: InputObject, gp: boolean)
		if not gp and handle.IsOpen and input.KeyCode == Enum.KeyCode.Escape then
			handle:Close()
		end
	end)

	return handle
end

return UI
