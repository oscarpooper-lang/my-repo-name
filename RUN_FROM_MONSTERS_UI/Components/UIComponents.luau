--!strict
--[[
	RUN FROM MONSTERS — UIComponents.luau
	ReplicatedStorage > RUN_FROM_MONSTERS_UI > Components > UIComponents (ModuleScript)

	Reusable physical components: Button3D, Panel3D, Icon3D, Meter3D,
	Pill3D, Modal3D, AbilitySlot3D, Slider3D, Toggle3D, SegmentedSelector.

	Every component:
	- Has explicit visual anatomy + interaction states
	- Tracks/disconnects all RBXScriptConnections and Tweens
	- Exposes OnChanged / OnActivated / OnDeactivated / OnStateChanged
	- Implements :Destroy() that cleans up geometry + listeners
	- Never modifies authoritative gameplay state (goes through UINetwork)
]]

local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Root = ReplicatedStorage:WaitForChild("RUN_FROM_MONSTERS_UI")
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local Mesh3DForge = require(Root:WaitForChild("Mesh3DForge"))
local UIAnimator = require(Core:WaitForChild("UIAnimator"))
local UINetwork = require(Root:WaitForChild("UINetwork"))

export type ButtonState = "Normal" | "Hover" | "Pressed" | "Active" | "Disabled" | "Loading"
export type IconKind = Mesh3DForge.IconKind

--// SHARED HELPERS --------------------------------------------------------

local function makeUICorner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

local function makeUIStroke(parent: Instance, color: Color3, thickness: number, transparency: number?)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function makeUIGradient(parent: Instance, c1: Color3, c2: Color3, rotation: number?)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, c1),
		ColorSequenceKeypoint.new(1, c2),
	})
	g.Rotation = rotation or 90
	g.Parent = parent
	return g
end

local function makeLabel(parent: Instance, text: string, font: Enum.Font, size: number, color: Color3, pos: UDim2, size2: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.Text = text
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.BackgroundTransparency = 1
	l.Position = pos
	l.Size = size2
	l.TextXAlignment = Enum.TextXAlignment.Center
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.Parent = parent
	return l
end

--// ICON3D ----------------------------------------------------------------

export type Icon3DHandle = {
	Frame: Frame,
	Viewport: ViewportFrame,
	Assembly: Mesh3DForge.AssemblyHandle,
	Kind: IconKind,
	Accent: Color3,
	_State: string,
	_Destroyed: boolean,
	SetState: (self: Icon3DHandle, state: string) -> (),
	SetAccent: (self: Icon3DHandle, color: Color3) -> (),
	PlayActivation: (self: Icon3DHandle) -> (),
	Spin: (self: Icon3DHandle, enabled: boolean) -> (),
	Destroy: (self: Icon3DHandle) -> (),
}

local Icon3D = {}

function Icon3D.New(kind: IconKind, accent: Color3?, size: UDim2?): Icon3DHandle
	local acc = accent or UITheme.Colors.RunnerCyan
	local frame = Instance.new("Frame")
	frame.Size = size or UDim2.fromOffset(48, 48)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.ClipsDescendants = true

	local assembly = Mesh3DForge.MakeIcon(kind, acc, UDim2.fromScale(1, 1))
	assembly.Viewport.Size = UDim2.fromScale(1, 1)
	assembly.Viewport.BackgroundTransparency = 1
	assembly.Viewport.Parent = frame

	local handle: Icon3DHandle = {
		Frame = frame,
		Viewport = assembly.Viewport,
		Assembly = assembly,
		Kind = kind,
		Accent = acc,
		_State = "Default",
		_Destroyed = false,
	} :: any

	local spinConn: any = nil

	function handle:SetState(state: string)
		if self._Destroyed then return end
		self._State = state
		local map: {[string]: Mesh3DForge.AssemblyState} = {
			Default = "Default",
			Hover = "Hover",
			Active = "Active",
			Pressed = "Pressed",
			Disabled = "Disabled",
			Loading = "Loading",
		}
		assembly:SetState(map[state] or "Default")
	end

	function handle:SetAccent(color: Color3)
		if self._Destroyed then return end
		self.Accent = color
		assembly:SetAccent(color)
	end

	function handle:PlayActivation()
		if self._Destroyed then return end
		assembly:PlayActivation()
	end

	function handle:Spin(enabled: boolean)
		if self._Destroyed then return end
		if spinConn then
			spinConn:Disconnect()
			spinConn = nil
		end
		if enabled then
			local speed = if kind == "Coin" then 1.2 elseif kind == "Gear" then 0.4 else 0.8
			spinConn = UIAnimator.RegisterStep(function(dt: number)
				if self._Destroyed then return end
				local settings = UINetwork.Get("Settings")
				if UITheme.IsTouchDevice() or (type(settings) == "table" and settings.VFXQuality == false) then return end
				local ancestor: Instance? = self.Frame
				while ancestor do
					if ancestor:IsA("GuiObject") and not ancestor.Visible then return end
					if ancestor:IsA("ScreenGui") and not ancestor.Enabled then return end
					ancestor = ancestor.Parent
				end
				if not self.Frame.Parent then return end
				local cam = self.Viewport.CurrentCamera
				if cam then
					-- Orbit camera slightly for turntable feel (cheap, no part rotation)
					local t = os.clock() * speed
					cam.CFrame = CFrame.new(Vector3.new(math.sin(t) * 1.2, 0.5, math.cos(t) * 3.0), Vector3.new(0, 0.2, 0))
				end
			end)
		end
	end

	function handle:Destroy()
		if self._Destroyed then return end
		self._Destroyed = true
		if spinConn then
			spinConn:Disconnect()
			spinConn = nil
		end
		assembly:Destroy()
		frame:Destroy()
	end

	return handle
end

--// BUTTON3D --------------------------------------------------------------

export type Button3DHandle = {
	Root: TextButton,
	Front: Frame,
	Icon: Icon3DHandle?,
	Label: TextLabel,
	Accent: Color3,
	State: ButtonState,
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	OnActivated: RBXScriptSignal,
	OnDeactivated: RBXScriptSignal,
	OnStateChanged: RBXScriptSignal,
	SetState: (self: Button3DHandle, state: ButtonState) -> (),
	SetActive: (self: Button3DHandle, active: boolean) -> (),
	SetLoading: (self: Button3DHandle, loading: boolean) -> (),
	SetEnabled: (self: Button3DHandle, enabled: boolean) -> (),
	Destroy: (self: Button3DHandle) -> (),
}

local Button3D = {}

export type ButtonOptions = {
	Text: string?,
	Icon: IconKind?,
	Accent: Color3?,
	Size: UDim2?,
	Font: Enum.Font?,
	TextSize: number?,
	AutoButtonColor: boolean?,
}

function Button3D.New(opts: ButtonOptions?): Button3DHandle
	local accent = opts and opts.Accent or UITheme.Colors.RunnerCyan
	local root = Instance.new("TextButton")
	root.Size = opts and opts.Size or UDim2.fromOffset(180, 52)
	root.BackgroundColor3 = UITheme.Colors.Panel
	root.Text = ""
	root.AutoButtonColor = false
	root.BorderSizePixel = 0
	makeUICorner(root, 8)
	makeUIStroke(root, Color3.fromHex("#2A3650"), 1.5)
	makeUIGradient(root, Color3.fromHex("#162032"), Color3.fromHex("#0C101A"), 90)

	-- 3D assembly backdrop (subtle, behind label)
	local assembly = Mesh3DForge.MakeButtonAssembly({Accent = accent})
	assembly.Viewport.Size = UDim2.fromScale(1, 1)
	assembly.Viewport.BackgroundTransparency = 1
	assembly.Viewport.ZIndex = 1
	assembly.Viewport.Parent = root

	-- Front surface (depresses on press)
	local front = Instance.new("Frame")
	front.Size = UDim2.fromScale(1, 1)
	front.BackgroundColor3 = Color3.fromHex("#1A2233")
	front.BackgroundTransparency = 0.35
	front.BorderSizePixel = 0
	front.ZIndex = 2
	makeUICorner(front, 8)
	makeUIStroke(front, accent, 1, 0.4)
	front.Parent = root

	-- Accent rail (left)
	local rail = Instance.new("Frame")
	rail.Size = UDim2.new(0, 4, 1, 0)
	rail.BackgroundColor3 = accent
	rail.BorderSizePixel = 0
	rail.ZIndex = 3
	makeUICorner(rail, 2)
	rail.Parent = root

	-- Icon (left) + Label (center)
	local iconHandle: Icon3DHandle? = nil
	local labelX = UDim2.fromScale(0.5, 0.5)
	if opts and opts.Icon then
		local icon = Icon3D.New(opts.Icon, accent, UDim2.fromOffset(36, 36))
		iconHandle = icon
		icon.Frame.Position = UDim2.new(0, 10, 0.5, -18)
		icon.Frame.ZIndex = 4
		icon.Frame.Parent = root
		labelX = UDim2.new(0.5, 14, 0.5, 0)
	end

	local label = Instance.new("TextLabel")
	label.Text = opts and opts.Text or "BUTTON"
	label.Font = opts and opts.Font or UITheme.Fonts.Header
	label.TextSize = opts and opts.TextSize or 14
	label.TextColor3 = UITheme.Colors.PrimaryText
	label.BackgroundTransparency = 1
	label.Position = labelX
	label.Size = UDim2.new(1, if opts and opts.Icon then -60 else -12, 1, 0)
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.ZIndex = 4
	label.Parent = root

	local scale = Instance.new("UIScale")
	scale.Parent = root

	local handle: Button3DHandle = {
		Root = root,
		Front = front,
		Icon = iconHandle,
		Label = label,
		Accent = accent,
		State = "Normal",
		_Destroyed = false,
		_connections = {},
	} :: any

	local activated = Instance.new("BindableEvent")
	local deactivated = Instance.new("BindableEvent")
	local stateChanged = Instance.new("BindableEvent")
	handle.OnActivated = activated.Event
	handle.OnDeactivated = deactivated.Event
	handle.OnStateChanged = stateChanged.Event

	local selected = false
	local function setState(state: ButtonState)
		if handle._Destroyed then return end
		local old = handle.State
		handle.State = state
		assembly:SetState(if state == "Normal" then "Default" else state)
		if iconHandle then
			iconHandle:SetState(state)
		end
		-- Visual feedback beyond color: position + brightness + rail
		if state == "Hover" then
			UIAnimator.Play(scale, TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1.02})
			rail.BackgroundColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.2)
		elseif state == "Pressed" then
			UIAnimator.Play(scale, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 0.97})
		elseif state == "Active" then
			UIAnimator.Play(scale, TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1.01})
			rail.Size = UDim2.new(0, 6, 1, 0)
		elseif state == "Disabled" then
			UIAnimator.Play(scale, TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1})
			label.TextColor3 = UITheme.Colors.SecondaryText
		else
			UIAnimator.Play(scale, TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Scale = 1})
			label.TextColor3 = UITheme.Colors.PrimaryText
			rail.Size = UDim2.new(0, 4, 1, 0)
		end
		if old ~= state then
			stateChanged:Fire(state, old)
		end
	end

	function handle:SetState(state: ButtonState)
		setState(state)
	end

	function handle:SetActive(active: boolean)
		if handle._Destroyed then return end
		selected = active
		if active then
			setState("Active")
		else
			setState("Normal")
		end
	end

	function handle:SetLoading(loading: boolean)
		if handle._Destroyed then return end
		if loading then
			setState("Loading")
			root.Active = false
		else
			setState("Normal")
			root.Active = true
		end
	end

	function handle:SetEnabled(enabled: boolean)
		if handle._Destroyed then return end
		if enabled then
			root.Active = true
			setState("Normal")
		else
			root.Active = false
			setState("Disabled")
		end
	end

	-- Input wiring (mouse + touch unified via GuiButton events)
	local function onEnter()
		if handle.State == "Disabled" or handle.State == "Loading" then return end
		setState("Hover")
		if iconHandle then
			iconHandle:PlayActivation()
		end
	end
	local function onLeave()
		if handle.State == "Disabled" or handle.State == "Loading" then return end
		if handle.State == "Hover" or handle.State == "Pressed" then
			setState(if selected then "Active" else "Normal")
		end
	end
	local function onDown()
		if handle.State == "Disabled" or handle.State == "Loading" then return end
		setState("Pressed")
		UIAnimator.ButtonPress(front)
	end
	local function onUp()
		if handle.State == "Disabled" or handle.State == "Loading" then return end
		UIAnimator.ButtonRebound(front)
		setState(if selected then "Active" else "Normal")
	end
	table.insert(handle._connections, root.MouseEnter:Connect(onEnter))
	table.insert(handle._connections, root.MouseLeave:Connect(onLeave))
	table.insert(handle._connections, root.MouseButton1Down:Connect(onDown))
	table.insert(handle._connections, root.MouseButton1Up:Connect(onUp))
	table.insert(handle._connections, root.Activated:Connect(function()
		if handle.State ~= "Disabled" and handle.State ~= "Loading" then activated:Fire() end
	end))

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		for _, c in ipairs(handle._connections) do
			pcall(function() c:Disconnect() end)
		end
		table.clear(handle._connections)
		assembly:Destroy()
		if iconHandle then
			iconHandle:Destroy()
		end
		activated:Destroy()
		deactivated:Destroy()
		stateChanged:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// PANEL3D ---------------------------------------------------------------

export type Panel3DHandle = {
	Root: Frame,
	Content: Frame,
	Assembly: Mesh3DForge.AssemblyHandle,
	Variant: string,
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	Open: (self: Panel3DHandle) -> (),
	Close: (self: Panel3DHandle, onDone: (() -> ())?) -> (),
	SetVariant: (self: Panel3DHandle, variant: string) -> (),
	Destroy: (self: Panel3DHandle) -> (),
}

local Panel3D = {}

function Panel3D.New(size: UDim2, variant: string?, accent: Color3?): Panel3DHandle
	local acc = accent or UITheme.Colors.RunnerCyan
	local root = Instance.new("Frame")
	root.Size = size
	root.BackgroundColor3 = UITheme.Colors.Panel
	root.BorderSizePixel = 0
	makeUICorner(root, 10)
	makeUIStroke(root, Color3.fromHex("#2A3650"), 2)

	local assembly = Mesh3DForge.MakePanelAssembly({
		Variant = (variant or "Cyan") :: any,
		Accent = acc,
		ShowEnergyLine = true,
	})
	assembly.Viewport.Size = UDim2.fromScale(1, 1)
	assembly.Viewport.BackgroundTransparency = 1
	assembly.Viewport.ZIndex = 1
	assembly.Viewport.Parent = root

	local content = Instance.new("Frame")
	content.Size = UDim2.fromScale(1, 1)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ZIndex = 2
	content.Parent = root

	local scale = Instance.new("UIScale")
	scale.Parent = root

	local handle: Panel3DHandle = {
		Root = root,
		Content = content,
		Assembly = assembly,
		Variant = variant or "Cyan",
		_Destroyed = false,
		_connections = {},
	} :: any

	local panelGeneration = 0
	function handle:Open()
		if handle._Destroyed then return end
		panelGeneration += 1
		root.Visible = true
		local fitAttribute = root:GetAttribute("FitScale")
		local fitScale = if type(fitAttribute) == "number" then fitAttribute else 1
		scale.Scale = 0.94 * fitScale
		root.Rotation = 1.2
		UIAnimator.Play(scale, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Scale = fitScale})
		UIAnimator.Play(root, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {Rotation = 0})
		UIAnimator.FadeIn(content, 0.2)
	end

	function handle:Close(onDone: (() -> ())?)
		if handle._Destroyed then return end
		panelGeneration += 1
		local generation = panelGeneration
		local fitAttribute = root:GetAttribute("FitScale")
		local fitScale = if type(fitAttribute) == "number" then fitAttribute else 1
		UIAnimator.Play(scale, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Scale = 0.96 * fitScale})
		UIAnimator.Play(root, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {Rotation = -1})
		UIAnimator.FadeOut(content, 0.14)
		task.delay(0.16, function()
			if handle._Destroyed or generation ~= panelGeneration then return end
			root.Visible = false
			if onDone then
				onDone()
			end
		end)
	end

	function handle:SetVariant(v: string)
		handle.Variant = v
		local colors: {[string]: Color3} = {
			Cyan = UITheme.Colors.RunnerCyan,
			Red = UITheme.Colors.MonsterCrimson,
			Gold = UITheme.Colors.Gold,
			Purple = UITheme.Colors.Purple,
			Neutral = UITheme.Colors.NeutralSilver,
			Glass = Color3.fromHex("#7DD3FC"),
		}
		local c = colors[v] or UITheme.Colors.RunnerCyan
		assembly:SetAccent(c)
		makeUIStroke(root, c, 2, 0.3)
	end

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		for _, c in ipairs(handle._connections) do
			pcall(function() c:Disconnect() end)
		end
		assembly:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// METER3D ---------------------------------------------------------------

export type Meter3DHandle = {
	Root: Frame,
	Track: Frame,
	Fill: Frame,
	Segments: {Frame},
	Value: number,
	Accent: Color3,
	_Destroyed: boolean,
	SetValue: (self: Meter3DHandle, v: number, animate: boolean?) -> (),
	SetAccent: (self: Meter3DHandle, c: Color3) -> (),
	Destroy: (self: Meter3DHandle) -> (),
}

local Meter3D = {}

function Meter3D.New(size: UDim2, accent: Color3?, segments: number?): Meter3DHandle
	local acc = accent or UITheme.Colors.RunnerCyan
	local segCount = segments or 12
	local root = Instance.new("Frame")
	root.Size = size
	root.BackgroundColor3 = Color3.fromHex("#0A0F1C")
	root.BorderSizePixel = 0
	makeUICorner(root, 6)
	makeUIStroke(root, Color3.fromHex("#2A3650"), 1.5)

	local track = Instance.new("Frame")
	track.Size = UDim2.fromScale(1, 1)
	track.BackgroundTransparency = 1
	track.BorderSizePixel = 0
	track.Parent = root

	local segs: {Frame} = {}
	for i = 1, segCount do
		local seg = Instance.new("Frame")
		seg.Size = UDim2.new(1 / segCount, -3, 1, -6)
		seg.Position = UDim2.new((i - 1) / segCount, 2, 0, 3)
		seg.BackgroundColor3 = Color3.fromHex("#1E293B")
		seg.BorderSizePixel = 0
		makeUICorner(seg, 3)
		seg.Parent = track
		table.insert(segs, seg)
	end

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = acc
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	makeUICorner(fill, 6)
	makeUIGradient(fill, acc, acc:Lerp(Color3.new(1, 1, 1), 0.3), 0)
	fill.Parent = root

	local handle: Meter3DHandle = {
		Root = root,
		Track = track,
		Fill = fill,
		Segments = segs,
		Value = 0,
		Accent = acc,
		_Destroyed = false,
	} :: any

	function handle:SetValue(v: number, animate: boolean?)
		if handle._Destroyed then return end
		v = math.clamp(v, 0, 1)
		handle.Value = v
		local lit = math.floor(v * segCount + 0.001)
		for i, seg in ipairs(segs) do
			if i <= lit then
				seg.BackgroundColor3 = handle.Accent
			else
				seg.BackgroundColor3 = Color3.fromHex("#1E293B")
			end
		end
		if animate == false then
			fill.Size = UDim2.fromScale(v, 1)
		else
			UIAnimator.MeterFill(fill, v, 0.35)
		end
	end

	function handle:SetAccent(c: Color3)
		handle.Accent = c
		fill.BackgroundColor3 = c
		handle:SetValue(handle.Value, false)
	end

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// PILL3D ----------------------------------------------------------------

export type Pill3DHandle = {
	Root: Frame,
	Icon: Icon3DHandle,
	ValueLabel: TextLabel,
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	SetValue: (self: Pill3DHandle, v: number) -> (),
	Destroy: (self: Pill3DHandle) -> (),
}

local Pill3D = {}

function Pill3D.New(icon: IconKind, accent: Color3, size: UDim2?): Pill3DHandle
	local root = Instance.new("Frame")
	root.Size = size or UDim2.fromOffset(150, 40)
	root.BackgroundColor3 = UITheme.Colors.Panel
	root.BorderSizePixel = 0
	makeUICorner(root, 20)
	makeUIStroke(root, Color3.fromHex("#2A3650"), 1.5)
	makeUIGradient(root, Color3.fromHex("#162032"), Color3.fromHex("#0C101A"), 90)

	local iconHandle = Icon3D.New(icon, accent, UDim2.fromOffset(32, 32))
	iconHandle.Frame.Position = UDim2.new(0, 6, 0.5, -16)
	iconHandle.Frame.Parent = root
	iconHandle:Spin(icon == "Coin")

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Text = "0"
	valueLabel.Font = UITheme.Fonts.Number
	valueLabel.TextSize = 16
	valueLabel.TextColor3 = UITheme.Colors.PrimaryText
	valueLabel.BackgroundTransparency = 1
	valueLabel.Position = UDim2.new(0, 44, 0, 0)
	valueLabel.Size = UDim2.new(1, -50, 1, 0)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Left
	valueLabel.Parent = root

	local handle: Pill3DHandle = {
		Root = root,
		Icon = iconHandle,
		ValueLabel = valueLabel,
		_Destroyed = false,
		_connections = {},
	} :: any

	local current = 0

	function handle:SetValue(v: number)
		if handle._Destroyed then return end
		local old = current
		current = v
		UIAnimator.CountUp(valueLabel, old, v, 0.4, function(n: number)
			return UITheme.FormatNumber(n)
		end)
		iconHandle:PlayActivation()
		UIAnimator.Pulse(root, 1.04, 0.25)
	end

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		for _, c in ipairs(handle._connections) do
			pcall(function() c:Disconnect() end)
		end
		iconHandle:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// MODAL3D ---------------------------------------------------------------

export type Modal3DHandle = {
	Root: Frame,
	Panel: Panel3DHandle,
	Content: Frame,
	TitleLabel: TextLabel,
	CloseButton: Button3DHandle,
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	Open: (self: Modal3DHandle) -> (),
	Close: (self: Modal3DHandle) -> (),
	SetTitle: (self: Modal3DHandle, t: string) -> (),
	Destroy: (self: Modal3DHandle) -> (),
}

local Modal3D = {}

function Modal3D.New(size: UDim2, title: string, accent: Color3?): Modal3DHandle
	local acc = accent or UITheme.Colors.RunnerCyan
	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = Color3.fromHex("#000000")
	root.BackgroundTransparency = 0.55
	root.BorderSizePixel = 0
	root.Visible = false
	root.ZIndex = UITheme.ZIndex.Modal
	root.Active = true

	local panel = Panel3D.New(size, "Cyan", acc)
	panel.Root.Position = UDim2.fromScale(0.5, 0.5)
	panel.Root.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Root.ZIndex = UITheme.ZIndex.ModalContent
	panel.Root.Parent = root
	local function resizeModal()
		if size.X.Scale ~= 0 or size.Y.Scale ~= 0 then return end
		local w, h = root.AbsoluteSize.X, root.AbsoluteSize.Y
		if w > 0 and h > 0 and size.X.Offset > 0 and size.Y.Offset > 0 then
			local fitted = math.max(0.1, math.min(1, (w - 20) / size.X.Offset, (h - 20) / size.Y.Offset))
			panel.Root:SetAttribute("FitScale", fitted)
			local panelScale = panel.Root:FindFirstChildOfClass("UIScale")
			if panelScale then panelScale.Scale = fitted end
		end
	end
	local resizeConn = root:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeModal)
	resizeModal()

	-- Title plate
	local titleBar = Instance.new("Frame")
	titleBar.Size = UDim2.new(1, -24, 0, 52)
	titleBar.Position = UDim2.new(0, 12, 0, 12)
	titleBar.BackgroundColor3 = Color3.fromHex("#162032")
	titleBar.BorderSizePixel = 0
	makeUICorner(titleBar, 8)
	makeUIStroke(titleBar, acc, 1.5, 0.3)
	titleBar.ZIndex = 5
	titleBar.Parent = panel.Root

	local titleLabel = makeLabel(titleBar, title, UITheme.Fonts.Display, 20, UITheme.Colors.PrimaryText, UDim2.fromScale(0.5, 0.5), UDim2.new(1, -90, 1, 0))
	titleLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	titleLabel.ZIndex = 6

	local closeBtn = Button3D.New({Text = "X", Accent = UITheme.Colors.MonsterCrimson, Size = UDim2.fromOffset(48, 48), TextSize = 16})
	closeBtn.Root.Position = UDim2.new(1, -54, 0.5, -24)
	closeBtn.Root.ZIndex = 7
	closeBtn.Root.Parent = titleBar

	local content = Instance.new("Frame")
	content.Size = UDim2.new(1, -24, 1, -84)
	content.Position = UDim2.new(0, 12, 0, 76)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ZIndex = 4
	content.Parent = panel.Root

	local handle: Modal3DHandle = {
		Root = root,
		Panel = panel,
		Content = content,
		TitleLabel = titleLabel,
		CloseButton = closeBtn,
		_Destroyed = false,
		_connections = {},
	} :: any

	function handle:Open()
		if handle._Destroyed then return end
		resizeModal()
		root.Visible = true
		panel:Open()
		UIAnimator.FadeIn(root, 0.2)
		-- Stagger content children
		local children: {GuiObject} = {}
		for _, c in ipairs(content:GetChildren()) do
			if c:IsA("GuiObject") then
				table.insert(children, c)
			end
		end
		UIAnimator.Stagger(children, 0.04)
	end

	function handle:Close()
		if handle._Destroyed then return end
		panel:Close(function()
			if handle._Destroyed then return end
			root.Visible = false
		end)
	end

	function handle:SetTitle(t: string)
		titleLabel.Text = t
	end

	table.insert(handle._connections, closeBtn.OnActivated:Connect(function()
		handle:Close()
	end))
	-- Click outside to close
	table.insert(handle._connections, root.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			-- Only close if click is on backdrop (not panel)
			local pos = input.Position
			local absPos = panel.Root.AbsolutePosition
			local absSize = panel.Root.AbsoluteSize
			if pos.X < absPos.X or pos.X > absPos.X + absSize.X or pos.Y < absPos.Y or pos.Y > absPos.Y + absSize.Y then
				handle:Close()
			end
		end
	end))

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		resizeConn:Disconnect()
		for _, c in ipairs(handle._connections) do
			pcall(function() c:Disconnect() end)
		end
		closeBtn:Destroy()
		panel:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// ABILITYSLOT3D ---------------------------------------------------------

export type AbilitySlot3DHandle = {
	Root: TextButton,
	Assembly: Mesh3DForge.AssemblyHandle,
	Icon: Icon3DHandle,
	NameLabel: TextLabel,
	KeyLabel: TextLabel,
	CooldownOverlay: Frame,
	CooldownLabel: TextLabel,
	Ability: string,
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	OnActivated: RBXScriptSignal,
	SetCooldown: (self: AbilitySlot3DHandle, remaining: number, max: number) -> (),
	SetReady: (self: AbilitySlot3DHandle, ready: boolean) -> (),
	Destroy: (self: AbilitySlot3DHandle) -> (),
}

local AbilitySlot3D = {}

function AbilitySlot3D.New(ability: string, icon: IconKind, key: string, accent: Color3?): AbilitySlot3DHandle
	local acc = accent or UITheme.Colors.MonsterCrimson
	local root = Instance.new("TextButton")
	root.Size = UDim2.fromOffset(92, 92)
	root.BackgroundColor3 = Color3.fromHex("#140A12")
	root.Text = ""
	root.AutoButtonColor = false
	root.BorderSizePixel = 0
	makeUICorner(root, 10)
	makeUIStroke(root, Color3.fromHex("#2A1A2A"), 2)

	local assembly = Mesh3DForge.MakeAbilitySlot(acc, key)
	assembly.Viewport.Size = UDim2.fromScale(1, 1)
	assembly.Viewport.BackgroundTransparency = 1
	assembly.Viewport.ZIndex = 1
	assembly.Viewport.Parent = root

	local iconHandle = Icon3D.New(icon, acc, UDim2.fromOffset(48, 48))
	iconHandle.Frame.Position = UDim2.new(0.5, -24, 0, 18)
	iconHandle.Frame.ZIndex = 3
	iconHandle.Frame.Parent = root

	local nameLabel = makeLabel(root, ability, UITheme.Fonts.Header, 13, UITheme.Colors.PrimaryText, UDim2.new(0.5, 0, 1, -22), UDim2.new(1, -8, 0, 18))
	nameLabel.AnchorPoint = Vector2.new(0.5, 0)
	nameLabel.ZIndex = 4

	local keyLabel = makeLabel(root, key, UITheme.Fonts.Number, 11, UITheme.Colors.SecondaryText, UDim2.new(1, -6, 0, 4), UDim2.fromOffset(28, 18))
	keyLabel.AnchorPoint = Vector2.new(1, 0)
	keyLabel.ZIndex = 4

	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 0)
	overlay.Position = UDim2.new(0, 0, 1, 0)
	overlay.AnchorPoint = Vector2.new(0, 1)
	overlay.BackgroundColor3 = Color3.fromHex("#000000")
	overlay.BackgroundTransparency = 0.45
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 5
	overlay.Visible = false
	overlay.Parent = root

	local cdLabel = makeLabel(root, "", UITheme.Fonts.Number, 16, UITheme.Colors.PrimaryText, UDim2.fromScale(0.5, 0.5), UDim2.fromOffset(60, 24))
	cdLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	cdLabel.ZIndex = 6
	cdLabel.Visible = false

	local handle: AbilitySlot3DHandle = {
		Root = root,
		Assembly = assembly,
		Icon = iconHandle,
		NameLabel = nameLabel,
		KeyLabel = keyLabel,
		CooldownOverlay = overlay,
		CooldownLabel = cdLabel,
		Ability = ability,
		_Destroyed = false,
		_connections = {},
	} :: any

	local activated = Instance.new("BindableEvent")
	handle.OnActivated = activated.Event

	local readyState = true
	function handle:SetCooldown(remaining: number, max: number)
		if handle._Destroyed then return end
		if remaining <= 0 or max <= 0 then
			handle:SetReady(true)
			return
		end
		readyState = false
		local frac = math.clamp(remaining / max, 0, 1)
		overlay.Visible = true
		cdLabel.Visible = true
		overlay.Size = UDim2.fromScale(1, frac)
		cdLabel.Text = string.format("%.1f", remaining)
		assembly:SetState("Disabled")
		iconHandle:SetState("Disabled")
	end

	function handle:SetReady(ready: boolean)
		if handle._Destroyed then return end
		readyState = ready
		if ready then
			overlay.Visible = false
			cdLabel.Visible = false
			assembly:SetState("Active")
			iconHandle:SetState("Active")
		else
			assembly:SetState("Disabled")
			iconHandle:SetState("Disabled")
		end
	end

	table.insert(handle._connections, root.MouseEnter:Connect(function()
		if not handle._Destroyed and readyState then assembly:SetState("Hover"); iconHandle:SetState("Hover") end
	end))
	table.insert(handle._connections, root.MouseLeave:Connect(function()
		if not handle._Destroyed and readyState then assembly:SetState("Active"); iconHandle:SetState("Active") end
	end))
	table.insert(handle._connections, root.Activated:Connect(function()
		if not handle._Destroyed and readyState then activated:Fire() end
	end))

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		for _, c in ipairs(handle._connections) do
			pcall(function() c:Disconnect() end)
		end
		iconHandle:Destroy()
		assembly:Destroy()
		activated:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// SLIDER3D --------------------------------------------------------------

export type Slider3DHandle = {
	Root: Frame,
	Track: Frame,
	Fill: Frame,
	Knob: TextButton,
	ValueLabel: TextLabel,
	Value: number, -- 0..1
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	OnChanged: RBXScriptSignal,
	SetValue: (self: Slider3DHandle, v: number, fire: boolean?) -> (),
	Destroy: (self: Slider3DHandle) -> (),
}

local Slider3D = {}

function Slider3D.New(size: UDim2, accent: Color3?): Slider3DHandle
	local acc = accent or UITheme.Colors.RunnerCyan
	local root = Instance.new("Frame")
	root.Size = size
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0

	local track = Instance.new("Frame")
	track.Name = "Slider_Track"
	track.Active = true
	track.Size = UDim2.new(1, -70, 0, 10)
	track.Position = UDim2.new(0, 0, 0.5, -5)
	track.BackgroundColor3 = Color3.fromHex("#0A0F1C")
	track.BorderSizePixel = 0
	makeUICorner(track, 5)
	makeUIStroke(track, Color3.fromHex("#2A3650"), 1.5)
	track.Parent = root

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0.8, 1)
	fill.BackgroundColor3 = acc
	fill.BorderSizePixel = 0
	makeUICorner(fill, 5)
	makeUIGradient(fill, acc, acc:Lerp(Color3.new(1, 1, 1), 0.3), 0)
	fill.Parent = track

	local knob = Instance.new("TextButton")
	knob.Size = UDim2.fromOffset(48, 48)
	knob.Position = UDim2.new(0.8, -24 - 70 * 0.8, 0.5, -24)
	knob.BackgroundColor3 = Color3.fromHex("#1A2233")
	knob.Text = ""
	knob.AutoButtonColor = false
	knob.BorderSizePixel = 0
	makeUICorner(knob, 13)
	makeUIStroke(knob, acc, 2)
	-- Knob center dot
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(10, 10)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.BackgroundColor3 = acc
	dot.BorderSizePixel = 0
	makeUICorner(dot, 5)
	dot.Parent = knob
	knob.Parent = root

	local valueLabel = Instance.new("TextLabel")
	valueLabel.Text = "80%"
	valueLabel.Font = UITheme.Fonts.Number
	valueLabel.TextSize = 14
	valueLabel.TextColor3 = UITheme.Colors.PrimaryText
	valueLabel.BackgroundTransparency = 1
	valueLabel.Position = UDim2.new(1, -64, 0.5, -12)
	valueLabel.Size = UDim2.fromOffset(64, 24)
	valueLabel.Parent = root

	local handle: Slider3DHandle = {
		Root = root,
		Track = track,
		Fill = fill,
		Knob = knob,
		ValueLabel = valueLabel,
		Value = 0.8,
		_Destroyed = false,
		_connections = {},
	} :: any

	local changed = Instance.new("BindableEvent")
	handle.OnChanged = changed.Event

	local dragging = false

	local function updateFromPosition(absX: number)
		local trackAbs = track.AbsolutePosition
		local trackSize = track.AbsoluteSize.X
		if trackSize <= 0 then return end
		local frac = math.clamp((absX - trackAbs.X) / trackSize, 0, 1)
		handle:SetValue(frac, true)
	end

	function handle:SetValue(v: number, fire: boolean?)
		if handle._Destroyed then return end
		v = math.clamp(v, 0, 1)
		handle.Value = v
		fill.Size = UDim2.fromScale(v, 1)
		knob.Position = UDim2.new(v, -24 - 70 * v, 0.5, -24)
		valueLabel.Text = string.format("%d%%", math.floor(v * 100 + 0.5))
		if fire ~= false then
			changed:Fire(v)
		end
	end

	-- Drag via InputBegan on track/knob + UserInputService.InputChanged
	local function beginDrag(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			updateFromPosition(input.Position.X)
		end
	end

	table.insert(handle._connections, track.InputBegan:Connect(beginDrag))
	table.insert(handle._connections, knob.InputBegan:Connect(beginDrag))
	table.insert(handle._connections, UserInputService.InputChanged:Connect(function(input: InputObject, processed: boolean)
		if handle._Destroyed or not dragging then return end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			updateFromPosition(input.Position.X)
		end
	end))
	table.insert(handle._connections, UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end))

	handle:SetValue(0.8, false)

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		dragging = false
		for _, c in ipairs(handle._connections) do
			pcall(function() c:Disconnect() end)
		end
		changed:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// TOGGLE3D (Rocker Switch) ----------------------------------------------

export type Toggle3DHandle = {
	Root: TextButton,
	Knob: Frame,
	OnLabel: TextLabel,
	OffLabel: TextLabel,
	Value: boolean,
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	OnChanged: RBXScriptSignal,
	SetValue: (self: Toggle3DHandle, v: boolean, fire: boolean?) -> (),
	Destroy: (self: Toggle3DHandle) -> (),
}

local Toggle3D = {}

function Toggle3D.New(size: UDim2, accent: Color3?): Toggle3DHandle
	local acc = accent or UITheme.Colors.SuccessGreen
	local root = Instance.new("TextButton")
	root.Size = size or UDim2.fromOffset(84, 36)
	root.BackgroundColor3 = Color3.fromHex("#0A0F1C")
	root.Text = ""
	root.AutoButtonColor = false
	root.BorderSizePixel = 0
	makeUICorner(root, 18)
	makeUIStroke(root, Color3.fromHex("#2A3650"), 1.5)

	local onLabel = makeLabel(root, "ON", UITheme.Fonts.Header, 11, UITheme.Colors.SuccessGreen, UDim2.new(0.25, 0, 0.5, 0), UDim2.new(0.5, 0, 1, 0))
	onLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	local offLabel = makeLabel(root, "OFF", UITheme.Fonts.Header, 11, UITheme.Colors.SecondaryText, UDim2.new(0.75, 0, 0.5, 0), UDim2.new(0.5, 0, 1, 0))
	offLabel.AnchorPoint = Vector2.new(0.5, 0.5)

	local knob = Instance.new("Frame")
	knob.Size = UDim2.new(0.5, -4, 1, -4)
	knob.Position = UDim2.new(0, 2, 0, 2)
	knob.BackgroundColor3 = Color3.fromHex("#1A2233")
	knob.BorderSizePixel = 0
	makeUICorner(knob, 16)
	makeUIStroke(knob, acc, 2)
	knob.Parent = root

	local handle: Toggle3DHandle = {
		Root = root,
		Knob = knob,
		OnLabel = onLabel,
		OffLabel = offLabel,
		Value = false,
		_Destroyed = false,
		_connections = {},
	} :: any

	local changed = Instance.new("BindableEvent")
	handle.OnChanged = changed.Event

	function handle:SetValue(v: boolean, fire: boolean?)
		if handle._Destroyed then return end
		handle.Value = v
		local targetPos = if v then UDim2.new(0.5, 2, 0, 2) else UDim2.new(0, 2, 0, 2)
		UIAnimator.Play(knob, TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {Position = targetPos})
		knob.BackgroundColor3 = if v then acc:Lerp(Color3.new(1, 1, 1), 0.15) else Color3.fromHex("#1A2233")
		onLabel.TextColor3 = if v then UITheme.Colors.SuccessGreen else UITheme.Colors.SecondaryText
		offLabel.TextColor3 = if v then UITheme.Colors.SecondaryText else UITheme.Colors.SecondaryText
		if fire ~= false then
			changed:Fire(v)
		end
	end

	table.insert(handle._connections, root.Activated:Connect(function()
		if not handle._Destroyed then handle:SetValue(not handle.Value, true) end
	end))

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		for _, c in ipairs(handle._connections) do
			pcall(function() c:Disconnect() end)
		end
		changed:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// SEGMENTED SELECTOR ----------------------------------------------------

export type SegmentedHandle = {
	Root: Frame,
	Buttons: {Button3DHandle},
	SelectedIndex: number,
	_Destroyed: boolean,
	_connections: {RBXScriptConnection},
	OnChanged: RBXScriptSignal,
	SetSelected: (self: SegmentedHandle, index: number, fire: boolean?) -> (),
	Destroy: (self: SegmentedHandle) -> (),
}

local SegmentedSelector = {}

function SegmentedSelector.New(options: {string}, size: UDim2, accent: Color3?): SegmentedHandle
	local acc = accent or UITheme.Colors.RunnerCyan
	local root = Instance.new("Frame")
	root.Size = size or UDim2.fromOffset(240, 40)
	root.BackgroundColor3 = Color3.fromHex("#0A0F1C")
	root.BorderSizePixel = 0
	makeUICorner(root, 8)
	makeUIStroke(root, Color3.fromHex("#2A3650"), 1.5)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 4)
	layout.Parent = root
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingRight = UDim.new(0, 4)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 4)
	pad.Parent = root

	local buttons: {Button3DHandle} = {}
	local handle: SegmentedHandle = {
		Root = root,
		Buttons = buttons,
		SelectedIndex = 1,
		_Destroyed = false,
		_connections = {},
	} :: any

	local changed = Instance.new("BindableEvent")
	handle.OnChanged = changed.Event

	for i, opt in ipairs(options) do
		local btn = Button3D.New({Text = opt, Accent = acc, Size = UDim2.new(1 / #options, -4, 1, 0), TextSize = 12})
		btn.Root.Parent = root
		table.insert(buttons, btn)
		local idx = i
		table.insert(handle._connections, btn.OnActivated:Connect(function()
			handle:SetSelected(idx, true)
		end))
	end

	function handle:SetSelected(index: number, fire: boolean?)
		if handle._Destroyed then return end
		index = math.clamp(index, 1, #buttons)
		handle.SelectedIndex = index
		for i, b in ipairs(buttons) do
			if i == index then
				b:SetActive(true)
			else
				b:SetActive(false)
			end
		end
		if fire ~= false then
			changed:Fire(index, options[index])
		end
	end

	handle:SetSelected(1, false)

	function handle:Destroy()
		if handle._Destroyed then return end
		handle._Destroyed = true
		for _, c in ipairs(handle._connections) do
			pcall(function() c:Disconnect() end)
		end
		for _, b in ipairs(buttons) do
			b:Destroy()
		end
		changed:Destroy()
		if root.Parent then
			root:Destroy()
		end
	end

	return handle
end

--// EXPORT ----------------------------------------------------------------

local AtomicButton = require(script.Parent:WaitForChild("Button"))
local AtomicCard = require(script.Parent:WaitForChild("Card"))
local AtomicModal = require(script.Parent:WaitForChild("Modal"))
local AtomicToast = require(script.Parent:WaitForChild("Toast"))
local AtomicRadialMeter = require(script.Parent:WaitForChild("RadialMeter"))
local AtomicStatRow = require(script.Parent:WaitForChild("StatRow"))

return {
	Button = AtomicButton,
	Card = AtomicCard,
	Modal = AtomicModal,
	Toast = AtomicToast,
	RadialMeter = AtomicRadialMeter,
	StatRow = AtomicStatRow,
	Icon3D = Icon3D,
	Button3D = Button3D,
	Panel3D = Panel3D,
	Meter3D = Meter3D,
	Pill3D = Pill3D,
	Modal3D = Modal3D,
	AbilitySlot3D = AbilitySlot3D,
	Slider3D = Slider3D,
	Toggle3D = Toggle3D,
	SegmentedSelector = SegmentedSelector,
}
