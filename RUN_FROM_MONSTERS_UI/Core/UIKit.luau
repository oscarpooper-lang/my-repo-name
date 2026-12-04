--!strict
--[[
	RUN FROM MONSTERS UI v6 — Core/UIKit.luau
	Horror-chrome art direction (UNMASKED reference: disciplined crimson / black /
	gold, chamfered panels, condensed display type):
	  - SlantedTab: composite trapezoid tabs (opaque wedges, background-safe)
	  - ChamferPanel: near-black face, thin red stroke, red corner notch
	  - BannerStrip: full-width title strip with angled end caps
	  - BevelButton / ArcadeModal: dark faces with accent stroke + accent bar
	  - FIXED ZIndex layering: children added to UIKit.Panel are ALWAYS visible on top!
	SquircleButton is kept for API compatibility but no longer used by the lobby.
]]

local UserInputService = game:GetService("UserInputService")
local UITheme = require(script.Parent:WaitForChild("UITheme"))
local UIAnimator = require(script.Parent:WaitForChild("UIAnimator"))
local Spring = require(script.Parent:WaitForChild("Spring"))
local Juice = require(script.Parent:WaitForChild("Juice"))
local UISounds = require(script.Parent:WaitForChild("UISounds"))
local IconRegistry = require(script.Parent:WaitForChild("IconRegistry"))
local SurfaceFX = require(script.Parent:WaitForChild("SurfaceFX"))
local DistortionFX = require(script.Parent:WaitForChild("DistortionFX"))
local Trove = require(script.Parent:WaitForChild("Trove"))

local INK = Color3.fromHex("#090C15")
local WHITE = Color3.new(1, 1, 1)
local UIKit = {}

function UIKit.New(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	if props then
		local parent = props.Parent
		for k, v in pairs(props) do
			if k ~= "Parent" then (inst :: any)[k] = v end
		end
		if parent then inst.Parent = parent end
	end
	if children then
		for _, c in ipairs(children) do c.Parent = inst end
	end
	return inst
end

function UIKit.Corner(r: number): UICorner
	return UIKit.New("UICorner", { CornerRadius = UDim.new(0, r) })
end

function UIKit.InkStroke(thickness: number?, color: Color3?): UIStroke
	return UIKit.New("UIStroke", {
		Color = color or INK,
		Thickness = thickness or 3,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function UIKit.Padding(top: number, right: number?, bottom: number?, left: number?): UIPadding
	local r = right or top
	local b = bottom or top
	local l = left or r
	return UIKit.New("UIPadding", {
		PaddingTop = UDim.new(0, top), PaddingRight = UDim.new(0, r),
		PaddingBottom = UDim.new(0, b), PaddingLeft = UDim.new(0, l),
	})
end

-- Playful cartoon white glossy shine pill (top-left corner highlight like hand-drawn Roblox UI!)
function UIKit.GlossPill(parent: Instance, width: number?, height: number?)
	UIKit.New("Frame", {
		Name = "GlossPill",
		Size = UDim2.fromOffset(width or 18, height or 6),
		Position = UDim2.fromOffset(8, 5),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = parent,
	}, { UIKit.Corner(99) })
end

function UIKit.StrokedLabel(props: { [string]: any }): TextLabel
	local d: { [string]: any } = {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Font = UITheme.Fonts.Display,
		TextSize = 14,
		TextColor3 = WHITE,
		TextStrokeColor3 = INK,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
	}
	for k, v in pairs(props) do d[k] = v end
	local lbl = UIKit.New("TextLabel", d)
	UIKit.New("UIStroke", {
		Color = INK,
		Thickness = 2.0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = lbl,
	})
	return lbl
end

-- FIXED ZIndex BevelPlate: returns (wrapper, face). Shadow is ZIndex 1, Face is ZIndex 2.
function UIKit.BevelPlate(opts: {
	Name: string?,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	TopColor: Color3?,
	BottomColor: Color3?,
	BackingColor: Color3?, -- Optional colorful comic/sticker offset backing!
	Radius: number?,
	Depth: number?,
	Parent: Instance?,
}): (Frame, Frame)
	local radius = opts.Radius or 14
	local depth = opts.Depth or 5
	local topC = opts.TopColor or UITheme.Chrome.FaceTop
	local botC = opts.BottomColor or UITheme.Chrome.FaceBottom

	local wrapper = UIKit.New("Frame", {
		Name = opts.Name or "BevelPlate",
		Size = opts.Size,
		Position = opts.Position or UDim2.fromScale(0, 0),
		AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		BackgroundTransparency = 1,
		Parent = opts.Parent,
	})

	-- Hard shadow / colorful sticker offset backing
	UIKit.New("Frame", {
		Name = "Backing",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(if opts.BackingColor then 5 else 0, depth),
		BackgroundColor3 = opts.BackingColor or INK,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = wrapper,
	}, {
		UIKit.Corner(radius),
		if opts.BackingColor then UIKit.InkStroke(3) else UIKit.Corner(radius),
	})

	local face = UIKit.New("Frame", {
		Name = "Face",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = wrapper,
	}, {
		UIKit.Corner(radius),
		UIKit.InkStroke(2.5),
		UIKit.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, topC),
				ColorSequenceKeypoint.new(1, botC),
			}),
		}),
	})
	-- Slim top highlight replaces the cartoon gloss pill.
	UIKit.New("Frame", {
		Name = "TopHighlight",
		Size = UDim2.new(1, -16, 0, 2),
		Position = UDim2.fromOffset(8, 3),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = face,
	}, { UIKit.Corner(1) })
	return wrapper, face
end

-- FIXED UIKit.Panel: Single Frame so ANY child parented directly to it is ALWAYS visible!
function UIKit.Panel(opts: { [string]: any }): Frame
	local radius = math.min(opts.Radius or 8, 8)
	local frame = UIKit.New("Frame", {
		Name = opts.Name or "Panel",
		Size = opts.Size or UDim2.fromOffset(260, 140),
		Position = opts.Position or UDim2.fromScale(0, 0),
		AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Parent = opts.Parent,
	}, {
		UIKit.Corner(radius),
		UIKit.InkStroke(2.5, opts.Accent or INK),
		UIKit.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, UITheme.Chrome.FaceTop),
				ColorSequenceKeypoint.new(1, UITheme.Chrome.FaceBottom),
			}),
		}),
	})
	SurfaceFX.ApplyTactileMaterial(frame, {
		Accent = opts.Accent or UITheme.Colors.RunnerCyan,
		Scanlines = opts.Scanlines == true,
		Brackets = opts.Brackets ~= false,
		Conduit = opts.Conduit == true,
		BracketLength = opts.BracketLength or 9,
	})
	return frame
end

--// HUMANIZED FLOATING SQUIRCLE ARCADE BUTTON (playful tilt + gloss pill + spring pop!)
export type SquircleHandle = {
	Root: TextButton,
	SetNotification: (self: SquircleHandle, text: string?) -> (),
	SetSelected: (self: SquircleHandle, selected: boolean) -> (),
	OnActivated: RBXScriptSignal,
	Destroy: (self: SquircleHandle) -> (),
}

function UIKit.SquircleButton(opts: {
	Name: string?,
	Label: string,
	Icon: string,
	TopColor: Color3,
	BottomColor: Color3,
	Tilt: number?,
	Size: UDim2?,
	Notification: string?,
	LayoutOrder: number?,
	Parent: Instance?,
	OnClick: (() -> ())?,
}): SquircleHandle
	local trove = Trove.New()
	local activated = trove:Add(Instance.new("BindableEvent"))
	local baseTilt = opts.Tilt or 0

	local btn = UIKit.New("TextButton", {
		Name = opts.Name or "SquircleBtn",
		Size = opts.Size or UDim2.fromOffset(68, 68),
		LayoutOrder = opts.LayoutOrder or 0,
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Rotation = baseTilt,
		Parent = opts.Parent,
	})
	local scale = UIKit.New("UIScale", { Scale = 1, Parent = btn })

	-- 3D sticker shadow
	UIKit.New("Frame", {
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(2, 5),
		BackgroundColor3 = INK,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = btn,
	}, { UIKit.Corner(16) })

	local face = UIKit.New("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = btn,
	}, {
		UIKit.Corner(16),
		UIKit.InkStroke(3),
		UIKit.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, opts.TopColor),
				ColorSequenceKeypoint.new(1, opts.BottomColor),
			}),
		}),
	})
	UIKit.GlossPill(face, 16, 5)

	-- Oversized icon popping out above top rim!
	local ic = IconRegistry.Create(opts.Icon, UDim2.fromOffset(42, 42), opts.TopColor, true)
	ic.AnchorPoint = Vector2.new(0.5, 0)
	ic.Position = UDim2.new(0.5, 0, 0, -8)
	ic.ZIndex = 5
	ic.Parent = face

	UIKit.StrokedLabel({
		Text = opts.Label,
		Font = UITheme.Fonts.Display,
		TextSize = 11,
		Position = UDim2.new(0, 0, 1, -19),
		Size = UDim2.new(1, 0, 0, 16),
		ZIndex = 6,
		Parent = face,
	})

	local notif = UIKit.StrokedLabel({
		Name = "Notif",
		Text = opts.Notification or "",
		TextSize = 11,
		BackgroundColor3 = UITheme.Colors.MonsterCrimson,
		BackgroundTransparency = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 6, 0, -6),
		Size = UDim2.fromOffset(22, 22),
		ZIndex = 10,
		Visible = (opts.Notification ~= nil and opts.Notification ~= ""),
		Parent = face,
	})
	UIKit.Corner(11).Parent = notif
	UIKit.InkStroke(2.5).Parent = notif

	trove:Connect(btn.MouseEnter, function()
		UISounds.Play("Hover", 1.06)
		Spring.Target(scale, Spring.Presets.Hover.Damping, Spring.Presets.Hover.Frequency, { Scale = 1.07 })
		Spring.Target(btn, 0.5, 6, { Rotation = baseTilt - 4 })
	end)
	trove:Connect(btn.MouseLeave, function()
		Spring.Target(scale, 0.65, 5.5, { Scale = 1 })
		Spring.Target(btn, 0.65, 5.5, { Rotation = baseTilt })
	end)
	trove:Connect(btn.MouseButton1Down, function()
		Spring.Target(scale, Spring.Presets.Press.Damping, Spring.Presets.Press.Frequency, { Scale = 0.94 })
	end)
	trove:Connect(btn.MouseButton1Up, function()
		Spring.Target(scale, 0.5, 6.5, { Scale = 1.05 })
	end)
	trove:Connect(btn.Activated, function()
		UISounds.Play("Click")
		activated:Fire()
		if opts.OnClick then opts.OnClick() end
	end)

	return {
		Root = btn,
		OnActivated = activated.Event,
		SetNotification = function(_self, txt: string?) notif.Text = txt or ""; notif.Visible = (txt ~= nil and txt ~= "") end,
		SetSelected = function(_self, sel: boolean)
			local st = face:FindFirstChildOfClass("UIStroke")
			if st then st.Color = if sel then WHITE else INK end
		end,
		Destroy = function() trove:Destroy(); btn:Destroy() end,
	}
end

--// HORROR-CHROME BEVEL BUTTON (dark face, accent stroke + accent bar)
export type BevelButtonHandle = {
	Root: TextButton,
	Label: TextLabel,
	SetText: (self: BevelButtonHandle, txt: string) -> (),
	SetDisabled: (self: BevelButtonHandle, dis: boolean) -> (),
	SetSelected: (self: BevelButtonHandle, sel: boolean) -> (),
	OnActivated: RBXScriptSignal,
	Destroy: (self: BevelButtonHandle) -> (),
}

function UIKit.BevelButton(opts: {
	Name: string?,
	Text: string?,
	Icon: string?,
	TopColor: Color3?,
	BottomColor: Color3?,
	Accent: Color3?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	TextSize: number?,
	LayoutOrder: number?,
	Parent: Instance?,
	OnClick: (() -> ())?,
}): BevelButtonHandle
	local trove = Trove.New()
	local activated = trove:Add(Instance.new("BindableEvent"))
	-- TopColor/Accent now drive the stroke + bar, not a full sticker fill.
	local accent = opts.TopColor or opts.Accent or UITheme.Chrome.Stroke
	local disabled = false
	local selected = false

	local btn = UIKit.New("TextButton", {
		Name = opts.Name or "BevelBtn",
		Size = opts.Size or UDim2.fromOffset(146, 40),
		Position = opts.Position or UDim2.fromScale(0, 0),
		AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		LayoutOrder = opts.LayoutOrder or 0,
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		Parent = opts.Parent,
	}, {
		UIKit.Corner(6),
		UIKit.New("UIStroke", {
			Name = "ButtonStroke",
			Color = accent,
			Thickness = 2,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		UIKit.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, UITheme.Chrome.FaceTop),
				ColorSequenceKeypoint.new(1, UITheme.Chrome.FaceBottom),
			}),
		}),
	})
	local stroke = btn:FindFirstChild("ButtonStroke") :: UIStroke
	local bar = UIKit.New("Frame", {
		Name = "AccentBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, -14, 0, 3),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = btn,
	}, { UIKit.Corner(1) })
	UIKit.New("Frame", {
		Name = "TopHighlight",
		Size = UDim2.new(1, -14, 0, 1),
		Position = UDim2.fromOffset(7, 2),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = btn,
	})
	local scale = UIKit.New("UIScale", { Scale = 1, Parent = btn })

	local hasIc = opts.Icon ~= nil and opts.Icon ~= ""
	local hasTxt = opts.Text ~= nil and opts.Text ~= ""
	if hasIc then
		local ic = IconRegistry.Create(opts.Icon :: string, UDim2.fromOffset(22, 22), accent, true)
		ic.AnchorPoint = Vector2.new(if hasTxt then 0 else 0.5, 0.5)
		ic.Position = if hasTxt then UDim2.new(0, 8, 0.5, 0) else UDim2.fromScale(0.5, 0.5)
		ic.ZIndex = 4
		ic.Parent = btn
	end

	local lbl = UIKit.StrokedLabel({
		Text = opts.Text or "",
		TextSize = opts.TextSize or 13,
		Position = if hasIc then UDim2.fromOffset(34, 0) else UDim2.fromScale(0, 0),
		Size = if hasIc then UDim2.new(1, -38, 1, 0) else UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = btn,
	})

	local function refreshChrome()
		if disabled then
			stroke.Color = UITheme.Tokens.Text.Muted
			bar.BackgroundColor3 = UITheme.Tokens.Text.Muted
		elseif selected then
			stroke.Color = WHITE
			bar.BackgroundColor3 = WHITE
		else
			stroke.Color = accent
			bar.BackgroundColor3 = accent
		end
	end

	trove:Connect(btn.MouseEnter, function()
		if disabled then return end
		UISounds.Play("Hover")
		stroke.Color = accent:Lerp(WHITE, 0.35)
		Spring.Target(scale, Spring.Presets.Hover.Damping, Spring.Presets.Hover.Frequency, { Scale = 1.04 })
	end)
	trove:Connect(btn.MouseLeave, function()
		refreshChrome()
		Spring.Target(scale, Spring.Presets.Hover.Damping, Spring.Presets.Hover.Frequency, { Scale = 1 })
	end)
	trove:Connect(btn.MouseButton1Down, function()
		if disabled then return end
		Spring.Target(scale, Spring.Presets.Press.Damping, Spring.Presets.Press.Frequency, { Scale = 0.94 })
	end)
	trove:Connect(btn.MouseButton1Up, function()
		Spring.Target(scale, 0.5, 6.5, { Scale = 1.03 })
	end)
	trove:Connect(btn.Activated, function()
		if disabled then return end
		UISounds.Play("Click")
		activated:Fire()
		if opts.OnClick then opts.OnClick() end
	end)

	return {
		Root = btn,
		Label = lbl,
		OnActivated = activated.Event,
		SetText = function(_self, t: string) lbl.Text = t end,
		SetDisabled = function(_self, d: boolean)
			disabled = d
			btn.BackgroundTransparency = if d then 0.5 else 0
			lbl.TextTransparency = if d then 0.45 else 0
			refreshChrome()
		end,
		SetSelected = function(_self, sel: boolean)
			selected = sel
			refreshChrome()
		end,
		Destroy = function() trove:Destroy(); btn:Destroy() end,
	}
end

--// SLANTED TRAPEZOID TAB (UNMASKED reference top dock)
-- Composite silhouette: opaque center block + two rotated side wedges inside a
-- clipped container. Every piece is tab-colored, so the shape is crisp over any
-- background (no background-color cutout tricks — safe over the 3D viewport).
export type SlantedTabHandle = {
	Root: TextButton,
	SetSelected: (self: SlantedTabHandle, sel: boolean) -> (),
	SetNotification: (self: SlantedTabHandle, text: string?) -> (),
	OnActivated: RBXScriptSignal,
	Destroy: (self: SlantedTabHandle) -> (),
}

function UIKit.SlantedTab(opts: {
	Name: string?,
	Label: string,
	Icon: string?,
	Width: number?,
	Height: number?,
	IconOnly: boolean?,
	Selected: boolean?,
	Notification: string?,
	LayoutOrder: number?,
	Parent: Instance?,
	OnClick: (() -> ())?,
}): SlantedTabHandle
	local trove = Trove.New()
	local activated = trove:Add(Instance.new("BindableEvent"))
	local W = opts.Width or 104
	local H = opts.Height or 40
	local topInset = math.clamp(H * 0.3, 6, 13)
	local wedgeHalf = 5
	local edgeInset = topInset + wedgeHalf
	local slantDeg = math.deg(math.atan(edgeInset / H))
	local selected = opts.Selected == true
	local iconOnly = opts.IconOnly == true

	local root = UIKit.New("TextButton", {
		Name = opts.Name or "SlantedTab",
		Size = UDim2.fromOffset(W, H),
		LayoutOrder = opts.LayoutOrder or 0,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Text = "",
		AutoButtonColor = false,
		Parent = opts.Parent,
	})
	local scale = UIKit.New("UIScale", { Scale = 1, Parent = root })

	local function paintFill(c: Color3)
		for _, piece in ipairs(root:GetChildren()) do
			if piece:IsA("GuiObject") and (piece.Name == "TabFace" or piece.Name == "TabWedge") then
				(piece :: Frame).BackgroundColor3 = c
			end
		end
	end

	-- Center block spans the full height between the slanted edges.
	UIKit.New("Frame", {
		Name = "TabFace",
		Position = UDim2.fromOffset(edgeInset, 0),
		Size = UDim2.fromOffset(W - edgeInset * 2, H),
		BackgroundColor3 = UITheme.Chrome.TabIdle,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = root,
	})
	for _, side in ipairs({ -1, 1 }) do
		UIKit.New("Frame", {
			Name = "TabWedge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(if side < 0 then edgeInset / 2 else W - edgeInset / 2, H / 2),
			Size = UDim2.fromOffset(wedgeHalf * 2, H * 1.9),
			Rotation = -slantDeg * side,
			BackgroundColor3 = UITheme.Chrome.TabIdle,
			BorderSizePixel = 0,
			ZIndex = 1,
			Parent = root,
		})
	end

	local bar = UIKit.New("Frame", {
		Name = "ActiveBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, -8, 0, 4),
		BackgroundColor3 = UITheme.Chrome.Strip,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = root,
	})
	UIKit.New("Frame", {
		Name = "TopHighlight",
		Position = UDim2.fromOffset(topInset + 4, 2),
		Size = UDim2.fromOffset(W - (topInset + 4) * 2, 1),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = root,
	})

	local hasIc = opts.Icon ~= nil and opts.Icon ~= ""
	local label: TextLabel? = nil
	if not iconOnly then
		label = UIKit.StrokedLabel({
			Text = opts.Label,
			Font = UITheme.Fonts.Display,
			TextSize = 13,
			Position = if hasIc then UDim2.fromOffset(30, 0) else UDim2.fromOffset(topInset, 0),
			Size = if hasIc then UDim2.new(1, -34 - topInset, 1, 0) else UDim2.new(1, -topInset * 2, 1, 0),
			TextXAlignment = if hasIc then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
			ZIndex = 3,
			Parent = root,
		})
	end
	if hasIc then
		local ic = IconRegistry.Create(opts.Icon :: string, UDim2.fromOffset(20, 20), WHITE, true)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = if iconOnly then UDim2.new(0.5, -10, 0.5, 0) else UDim2.new(0, topInset + 2, 0.5, 0)
		ic.ZIndex = 3
		ic.Parent = root
	end

	-- Notification badge tucked inside the top-right slant (container clips!).
	local notif = UIKit.StrokedLabel({
		Name = "Notif",
		Text = opts.Notification or "",
		TextSize = 10,
		BackgroundColor3 = UITheme.Colors.MonsterCrimson,
		BackgroundTransparency = 0,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -topInset - 2, 0, 3),
		Size = UDim2.fromOffset(20, 18),
		ZIndex = 4,
		Visible = (opts.Notification ~= nil and opts.Notification ~= ""),
		Parent = root,
	})
	UIKit.Corner(4).Parent = notif

	local function refresh()
		if selected then
			paintFill(UITheme.Chrome.TabActive)
			bar.BackgroundColor3 = UITheme.Chrome.TabActiveInk
			bar.BackgroundTransparency = 0
			if label then label.TextColor3 = UITheme.Chrome.TabActiveInk end
		else
			paintFill(UITheme.Chrome.TabIdle)
			bar.BackgroundColor3 = UITheme.Chrome.Strip
			bar.BackgroundTransparency = 0.45
			if label then label.TextColor3 = WHITE end
		end
	end
	refresh()

	trove:Connect(root.MouseEnter, function()
		UISounds.Play("Hover", 1.06)
		if not selected then
			paintFill(UITheme.Chrome.TabIdleHi)
			bar.BackgroundColor3 = UITheme.Chrome.Stroke
			bar.BackgroundTransparency = 0
		end
		Spring.Target(scale, Spring.Presets.Hover.Damping, Spring.Presets.Hover.Frequency, { Scale = 1.05 })
	end)
	trove:Connect(root.MouseLeave, function()
		refresh()
		Spring.Target(scale, 0.65, 5.5, { Scale = 1 })
	end)
	trove:Connect(root.MouseButton1Down, function()
		Spring.Target(scale, Spring.Presets.Press.Damping, Spring.Presets.Press.Frequency, { Scale = 0.93 })
	end)
	trove:Connect(root.MouseButton1Up, function()
		Spring.Target(scale, 0.5, 6.5, { Scale = 1.03 })
	end)
	trove:Connect(root.Activated, function()
		UISounds.Play("Click")
		activated:Fire()
		if opts.OnClick then opts.OnClick() end
	end)

	return {
		Root = root,
		OnActivated = activated.Event,
		SetSelected = function(_self, sel: boolean) selected = sel; refresh() end,
		SetNotification = function(_self, txt: string?) notif.Text = txt or ""; notif.Visible = (txt ~= nil and txt ~= "") end,
		Destroy = function() trove:Destroy(); root:Destroy() end,
	}
end

--// CHAMFER PANEL (near-black face, thin red stroke, red corner notch)
function UIKit.ChamferPanel(opts: { [string]: any }): Frame
	local radius = math.min(opts.Radius or 4, 6)
	local accent: Color3 = opts.Accent or UITheme.Chrome.Stroke
	local frame = UIKit.New("Frame", {
		Name = opts.Name or "ChamferPanel",
		Size = opts.Size or UDim2.fromOffset(260, 140),
		Position = opts.Position or UDim2.fromScale(0, 0),
		AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Parent = opts.Parent,
	}, {
		UIKit.Corner(radius),
		UIKit.New("UIStroke", {
			Name = "PanelStroke",
			Color = accent,
			Thickness = 2,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
		UIKit.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, UITheme.Chrome.FaceTop),
				ColorSequenceKeypoint.new(1, UITheme.Chrome.FaceBottom),
			}),
		}),
	})
	-- Red corner notch overlapping the top-left edge (reference LOBBY plate).
	UIKit.New("Frame", {
		Name = "CornerNotch",
		Position = UDim2.fromOffset(12, -5),
		Size = UDim2.fromOffset(38, 10),
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = frame,
	}, { UIKit.Corner(2) })
	UIKit.New("Frame", {
		Name = "TopHighlight",
		Size = UDim2.new(1, -20, 0, 1),
		Position = UDim2.fromOffset(10, 3),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = frame,
	})
	if opts.Title ~= nil then
		UIKit.StrokedLabel({
			Name = "PanelTitle",
			Text = opts.Title,
			Font = UITheme.Fonts.Display,
			TextSize = opts.TitleSize or 18,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(14, 8),
			Size = UDim2.new(1, -28, 0, 26),
			ZIndex = 5,
			Parent = frame,
		})
	end
	SurfaceFX.ApplyTactileMaterial(frame, {
		Accent = accent,
		Scanlines = opts.Scanlines == true,
		Brackets = opts.Brackets ~= false,
		Conduit = opts.Conduit == true,
		BracketLength = opts.BracketLength or 10,
	})
	return frame
end

--// BANNER STRIP (UNMASKED-style title bar with angled end caps)
-- End caps are same-color 45° diamonds half-buried in the strip edges: the
-- silhouette angles outward with zero background cutouts (viewport-safe).
function UIKit.BannerStrip(opts: {
	Name: string?,
	Title: string,
	Width: number?,
	Height: number?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Parent: Instance?,
}): Frame
	local H = opts.Height or 34
	local W = opts.Width or 520
	local root = UIKit.New("Frame", {
		Name = opts.Name or "TitleStrip",
		Size = UDim2.fromOffset(W, H),
		Position = opts.Position or UDim2.fromScale(0, 0),
		AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = opts.Parent,
	})
	local cap = math.floor(H / math.sqrt(2) + 0.5)
	for _, side in ipairs({ -1, 1 }) do
		UIKit.New("Frame", {
			Name = "StripCap",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(if side < 0 then 0 else 1, 0, 0.5, 0),
			Size = UDim2.fromOffset(cap, cap),
			Rotation = 45,
			BackgroundColor3 = UITheme.Chrome.Strip,
			BorderSizePixel = 0,
			ZIndex = 1,
			Parent = root,
		})
	end
	UIKit.New("Frame", {
		Name = "StripFace",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = UITheme.Chrome.Strip,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = root,
	})
	UIKit.New("Frame", {
		Name = "StripEdge",
		Size = UDim2.new(1, 0, 0, 2),
		Position = UDim2.fromOffset(0, 0),
		BackgroundColor3 = UITheme.Chrome.StripBright,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = root,
	})
	UIKit.StrokedLabel({
		Name = "StripTitle",
		Text = opts.Title,
		Font = UITheme.Fonts.Display,
		TextSize = math.floor(H * 0.56),
		ZIndex = 3,
		Size = UDim2.fromScale(1, 1),
		Parent = root,
	})
	return root
end

--// FIGHTING-GAME TRAILING METER
export type MeterHandle = {
	Root: Frame,
	SetValue: (self: MeterHandle, fraction: number, instant: boolean?) -> (),
	SetColor: (self: MeterHandle, topColor: Color3) -> (),
	Destroy: (self: MeterHandle) -> (),
}

function UIKit.TrailingMeter(size: UDim2, color: Color3, parent: Instance?): MeterHandle
	local root = UIKit.New("Frame", {
		Name = "TrailingMeter",
		Size = size,
		BackgroundColor3 = Color3.fromHex("#080C17"),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = parent,
	}, { UIKit.Corner(7), UIKit.InkStroke(2.5) })

	local trail = UIKit.New("Frame", {
		Name = "Trail", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromHex("#FFFBEB"),
		BorderSizePixel = 0, ZIndex = 1, Parent = root,
	}, { UIKit.Corner(5) })

	local fill = UIKit.New("Frame", {
		Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = color,
		BorderSizePixel = 0, ZIndex = 2, ClipsDescendants = true, Parent = root,
	}, {
		UIKit.Corner(5),
		UIKit.New("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(0.45, Color3.fromRGB(235, 240, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 175, 200)),
			}),
		}),
		UIKit.New("Frame", {
			Name = "HotTip",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.new(0, 4, 1, 0),
			BackgroundColor3 = WHITE,
			BackgroundTransparency = 0.15,
			BorderSizePixel = 0,
			ZIndex = 4,
		}),
	})

	local lastVal = 1
	local lastColor: Color3? = nil
	return {
		Root = root,
		SetValue = function(_self, fraction: number, instant: boolean?)
			if not fill.Parent or not trail.Parent then
				return
			end
			local f = math.clamp(fraction, 0, 1)
			-- Skip unchanged values: no tween churn from ticking callers.
			if math.abs(f - lastVal) < 0.0015 then
				return
			end
			local target = UDim2.fromScale(f, 1)
			if instant then
				fill.Size = target; trail.Size = target
			elseif f < lastVal then
				UIAnimator.Play(fill, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = target }, "fill")
				task.delay(0.18, function()
					if trail.Parent then UIAnimator.Play(trail, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = target }, "trail") end
				end)
			else
				UIAnimator.Play(fill, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = target }, "fill")
				trail.Size = target
			end
			lastVal = f
		end,
		SetColor = function(_self, c: Color3)
			if c == lastColor or not fill.Parent then
				return
			end
			lastColor = c
			fill.BackgroundColor3 = c
		end,
		Destroy = function() root:Destroy() end,
	}
end

--// HUMANIZED STICKER-STYLE ARCADE MODAL (Pop-out top-left header tab + corner X + offset purple/cyan backing!)
export type ModalHandle = {
	Backdrop: TextButton,
	Content: Frame,
	IsOpen: boolean,
	Open: (self: ModalHandle) -> (),
	Close: (self: ModalHandle) -> (),
	OnClosed: RBXScriptSignal,
	Destroy: (self: ModalHandle) -> (),
}

function UIKit.ArcadeModal(opts: {
	Name: string,
	Title: string,
	Icon: string?,
	HeaderTop: Color3,
	HeaderBottom: Color3,
	MaxSize: Vector2,
	Parent: Instance,
}): ModalHandle
	local trove = Trove.New()
	local closed = trove:Add(Instance.new("BindableEvent"))

	local backdrop = UIKit.New("TextButton", {
		Name = opts.Name,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromHex("#04060D"),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		Parent = opts.Parent,
	})

	-- Main modal plate: near-black face, thin red stroke, hard ink shadow.
	-- (HeaderTop now tints the header underline only — no sticker backing.)
	local wrap, face = UIKit.BevelPlate({
		Name = "ModalPlate",
		Size = UDim2.fromScale(0.9, 0.84),
		Position = UDim2.fromScale(0.5, 0.52),
		AnchorPoint = Vector2.new(0.5, 0.5),
		TopColor = UITheme.Chrome.FaceTop,
		BottomColor = UITheme.Chrome.FaceBottom,
		Radius = 8,
		Depth = 7,
		Parent = backdrop,
	})
	local faceStroke = face:FindFirstChildOfClass("UIStroke") :: UIStroke
	faceStroke.Name = "ModalStroke"
	faceStroke.Color = UITheme.Chrome.Stroke
	UIKit.New("UISizeConstraint", { MaxSize = opts.MaxSize, MinSize = Vector2.new(310, 260), Parent = wrap })
	local scale = UIKit.New("UIScale", { Scale = 1, Parent = wrap })

	-- Disciplined header tab overlapping the TOP-LEFT border: dark face, red
	-- underline in the modal's identity color, condensed white title.
	local headerTab = UIKit.New("Frame", {
		Name = "HeaderTab",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 46),
		Position = UDim2.fromOffset(18, -23),
		BackgroundColor3 = Color3.fromHex("#131A2E"),
		BorderSizePixel = 0,
		ZIndex = 8,
		Parent = face,
	}, {
		UIKit.Corner(6),
		UIKit.InkStroke(2, UITheme.Chrome.Stroke),
		UIKit.Padding(0, 18, 0, 14),
	})
	UIKit.New("Frame", {
		Name = "HeaderUnderline",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, -20, 0, 3),
		BackgroundColor3 = opts.HeaderTop,
		BorderSizePixel = 0,
		ZIndex = 9,
		Parent = headerTab,
	}, { UIKit.Corner(1) })

	local tabRow = UIKit.New("Frame", {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 48),
		BackgroundTransparency = 1,
		ZIndex = 9,
		Parent = headerTab,
	}, { UIKit.New("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 8) }) })

	if opts.Icon then
		local ic = IconRegistry.Create(opts.Icon, UDim2.fromOffset(30, 30), WHITE, true)
		ic.Parent = tabRow
	end
	UIKit.StrokedLabel({
		Text = opts.Title,
		Font = UITheme.Fonts.Display,
		TextSize = 19,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 46),
		Parent = tabRow,
	})

	-- Red-chrome X overlapping the TOP-RIGHT corner (inherits BevelButton).
	local closeBtn = UIKit.BevelButton({
		Text = "X",
		TopColor = UITheme.Chrome.Stroke,
		Size = UDim2.fromOffset(42, 42),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 4),
		TextSize = 18,
		Parent = face,
	})
	closeBtn.Root.ZIndex = 12

	SurfaceFX.ApplyTactileMaterial(face, {
		Accent = opts.HeaderTop,
		Scanlines = false,
		Brackets = true,
		Conduit = false,
		BracketLength = 12,
	})

	local content = UIKit.New("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(16, 36),
		Size = UDim2.new(1, -32, 1, -50),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = face,
	})

	local handle: ModalHandle = {
		Backdrop = backdrop,
		Content = content,
		IsOpen = false,
		OnClosed = closed.Event,
		Open = function(self)
			if self.IsOpen then return end
			self.IsOpen = true
			backdrop.Visible = true
			UISounds.Play("Open")
			DistortionFX.SetModalDOF(true)
			DistortionFX.ChromaticPulse(0.28, 0.22)
			scale.Scale = 0.85
			Spring.Target(scale, Spring.Presets.Modal.Damping, Spring.Presets.Modal.Frequency, { Scale = 1 })
			local kids: { GuiObject } = {}
			for _, c in ipairs(content:GetChildren()) do if c:IsA("GuiObject") then table.insert(kids, c) end end
			if #kids > 0 then Juice.CascadeIn(kids, 0.035) end
		end,
		Close = function(self)
			if not self.IsOpen then return end
			self.IsOpen = false
			backdrop.Visible = false
			UISounds.Play("Close")
			DistortionFX.SetModalDOF(false)
			closed:Fire()
		end,
		Destroy = function() closeBtn:Destroy(); trove:Destroy(); backdrop:Destroy() end,
	}

	trove:Connect(closeBtn.OnActivated, function() handle:Close() end)
	trove:Connect(backdrop.Activated, function() handle:Close() end)
	trove:Connect(UserInputService.InputBegan, function(input, gp)
		if not gp and handle.IsOpen and input.KeyCode == Enum.KeyCode.Escape then handle:Close() end
	end)

	return handle
end

return UIKit
