--!strict
--[[
	RUN FROM MONSTERS UI — Components/Card.luau
	AAA Tactile Holographic Card:
	  - Smoked diagonal glass sheen, micro-scanline carbon weave & aerospace corner brackets (SurfaceFX)
	  - Interactive 3D cursor-tracking parallax tilt + moving holographic specular foil glint
	  - Spring press compression + neon ripple on click
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local Juice = require(Core:WaitForChild("Juice"))
local SurfaceFX = require(Core:WaitForChild("SurfaceFX"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local Trove = require(Core:WaitForChild("Trove"))

export type CardOptions = {
	Name: string?,
	Title: string?,
	Subtitle: string?,
	Badge: string?,
	Icon: string?,
	Accent: Color3?,
	Size: UDim2?,
	Parent: Instance?,
	Interactive: boolean?,
	OnClick: (() -> ())?,
}

export type CardHandle = {
	Root: GuiObject,
	TitleLabel: TextLabel,
	SubtitleLabel: TextLabel,
	BadgeLabel: TextLabel,
	Destroy: (self: CardHandle) -> (),
}

local Card = {}

function Card.New(opts: CardOptions): CardHandle
	local trove = Trove.New()
	local accent = opts.Accent or UITheme.Tokens.Surface.Border
	local interactive = opts.Interactive == true or opts.OnClick ~= nil

	local root: GuiObject
	if interactive then
		local btn = Instance.new("TextButton")
		btn.AutoButtonColor = false
		btn.Text = ""
		root = btn
	else
		root = Instance.new("Frame")
	end
	root.Name = opts.Name or "AtomicCard"
	root.Size = opts.Size or UDim2.fromOffset(156, 148)
	root.BackgroundColor3 = UITheme.Tokens.Surface.Elevated
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Parent = opts.Parent
	trove:Add(root)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, UITheme.Tokens.Radius.Medium)
	corner.Parent = root

	local stroke = Instance.new("UIStroke")
	stroke.Color = accent
	stroke.Thickness = UITheme.Tokens.Stroke.Medium
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = root

	-- AAA Procedural Tactile Material (smoked glass sheen, scanline weave, aerospace brackets, energy conduit)
	SurfaceFX.ApplyTactileMaterial(root, {
		Accent = accent,
		Scanlines = true,
		Brackets = true,
		Conduit = true,
		BracketLength = 8,
	})

	local iconObj: GuiObject? = nil
	if opts.Icon then
		local ic = IconRegistry.Create(opts.Icon, UDim2.fromOffset(52, 52), accent)
		ic.AnchorPoint = Vector2.new(0.5, 0)
		ic.Position = UDim2.new(0.5, 0, 0, 12)
		ic.ZIndex = 6
		ic.Parent = root
		iconObj = ic
	end

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(8, 70)
	title.Size = UDim2.new(1, -16, 0, 26)
	title.Font = UITheme.Fonts.Header
	title.Text = opts.Title or ""
	title.TextSize = 12
	title.TextWrapped = true
	title.TextColor3 = UITheme.Tokens.Text.Primary
	title.ZIndex = 6
	title.Parent = root

	local sub = Instance.new("TextLabel")
	sub.Name = "Subtitle"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.fromOffset(8, 98)
	sub.Size = UDim2.new(1, -16, 0, 18)
	sub.Font = UITheme.Fonts.Body
	sub.Text = opts.Subtitle or ""
	sub.TextSize = 11
	sub.TextColor3 = UITheme.Tokens.Text.Secondary
	sub.ZIndex = 6
	sub.Parent = root

	local badge = Instance.new("TextLabel")
	badge.Name = "Badge"
	badge.BackgroundTransparency = 1
	badge.Position = UDim2.new(0, 8, 1, -24)
	badge.Size = UDim2.new(1, -16, 0, 18)
	badge.Font = UITheme.Fonts.DisplayBold
	badge.Text = opts.Badge or ""
	badge.TextSize = 11
	badge.TextColor3 = accent
	badge.ZIndex = 6
	badge.Parent = root

	if interactive and root:IsA("TextButton") then
		trove:Add(Juice.AttachSpringButton(root, root))
		trove:Add(SurfaceFX.AttachTilt3D(root, {
			MaxRotationDeg = 4.0,
			ParallaxPx = 7,
			HoverScale = 1.05,
			DepthChild = iconObj,
			Accent = accent,
		}))
		trove:Connect(root.Activated, function()
			Juice.Ripple(root, accent)
			if opts.OnClick then opts.OnClick() end
		end)
	end

	return {
		Root = root,
		TitleLabel = title,
		SubtitleLabel = sub,
		BadgeLabel = badge,
		Destroy = function() trove:Destroy() end,
	}
end

return Card
