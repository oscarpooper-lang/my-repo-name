--!strict
--[[
	RUN FROM MONSTERS UI — Core/SurfaceFX.luau
	AAA Procedural Tactile Material, Machined Glassmorphism & 3D Cursor-Tilt Parallax Engine.

	Replaces flat solid fills & basic cartoon pills with multi-layered procedural surface depth:
	  - SurfaceFX.ApplyTactileMaterial(frame, opts)
	      Adds:
	        1. Smoked diagonal glass-sheen UIGradient (3-stop specular rim)
	        2. Procedural micro-scanline / carbon-weave texture overlay (zero external asset IDs)
	        3. Precision 4-corner aerospace L-brackets + top glowing energy conduit
	        4. Inner recessed hairline rim stroke
	  - SurfaceFX.AttachTilt3D(target, opts)
	      Tracks cursor relative to any Card, Slot, or Modal:
	        * Smooth spring rotation/parallax tilt on hover
	        * Dynamic moving specular holographic foil reflection sliding opposite cursor
	        * Depth-shifted inner icon/content layer for real layered parallax feel
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Spring = require(script.Parent:WaitForChild("Spring"))
local UIStore = require(script.Parent:WaitForChild("UIStore"))

export type MaterialOptions = {
	Accent: Color3?,
	Scanlines: boolean?,
	Brackets: boolean?,
	Conduit: boolean?,
	GlassAlpha: number?,
	BracketLength: number?,
}

export type Tilt3DOptions = {
	MaxRotationDeg: number?,
	ParallaxPx: number?,
	HoverScale: number?,
	DepthChild: GuiObject?,
	Accent: Color3?,
}

local SurfaceFX = {}
local WHITE = Color3.new(1, 1, 1)

-- 1. Procedural Micro-Scanline / Carbon Weave Overlay (pure GuiObjects, 100% crisp at any DPI)
local function addScanlineWeave(parent: GuiObject, accent: Color3, lineCount: number)
	local holder = Instance.new("Frame")
	holder.Name = "SurfaceFX_Scanlines"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ClipsDescendants = true
	holder.ZIndex = parent.ZIndex
	holder.Parent = parent

	local corner = parent:FindFirstChildOfClass("UICorner")
	if corner then corner:Clone().Parent = holder end

	for i = 1, lineCount do
		local line = Instance.new("Frame")
		line.Name = "SL_" .. tostring(i)
		line.Size = UDim2.new(1, 0, 0, 1)
		line.Position = UDim2.fromScale(0, i / (lineCount + 1))
		line.BackgroundColor3 = if i % 3 == 0 then accent else WHITE
		line.BackgroundTransparency = if i % 3 == 0 then 0.89 else 0.94
		line.BorderSizePixel = 0
		line.ZIndex = holder.ZIndex
		line.Parent = holder
	end
end

-- 2. Precision Aerospace 4-Corner L-Brackets (tactical chamfered framing)
local function addCornerBrackets(parent: GuiObject, accent: Color3, len: number)
	local holder = Instance.new("Frame")
	holder.Name = "SurfaceFX_Brackets"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.ZIndex = parent.ZIndex + 4
	holder.Parent = parent

	local thick = 2
	local corners = {
		{ Ax = 0, Ay = 0, Px = 0, Py = 0, Ox = 4,  Oy = 4,  Hx = 1, Vy = 1 },
		{ Ax = 1, Ay = 0, Px = 1, Py = 0, Ox = -4, Oy = 4,  Hx = 1, Vy = 1 },
		{ Ax = 0, Ay = 1, Px = 0, Py = 1, Ox = 4,  Oy = -4, Hx = 1, Vy = 1 },
		{ Ax = 1, Ay = 1, Px = 1, Py = 1, Ox = -4, Oy = -4, Hx = 1, Vy = 1 },
	}
	for idx, c in ipairs(corners) do
		local h = Instance.new("Frame")
		h.Name = "BH_" .. tostring(idx)
		h.AnchorPoint = Vector2.new(c.Ax, c.Ay)
		h.Position = UDim2.new(c.Px, c.Ox, c.Py, c.Oy)
		h.Size = UDim2.fromOffset(len, thick)
		h.BackgroundColor3 = accent
		h.BackgroundTransparency = 0.22
		h.BorderSizePixel = 0
		h.ZIndex = holder.ZIndex
		h.Parent = holder

		local v = Instance.new("Frame")
		v.Name = "BV_" .. tostring(idx)
		v.AnchorPoint = Vector2.new(c.Ax, c.Ay)
		v.Position = UDim2.new(c.Px, c.Ox, c.Py, c.Oy)
		v.Size = UDim2.fromOffset(thick, len)
		v.BackgroundColor3 = accent
		v.BackgroundTransparency = 0.22
		v.BorderSizePixel = 0
		v.ZIndex = holder.ZIndex
		v.Parent = holder
	end
end

function SurfaceFX.ApplyTactileMaterial(frame: GuiObject, opts: MaterialOptions?): Frame
	-- Idempotent: material dressing is construction-time work. A second call on
	-- the same frame returns the existing sheen instead of stacking ~15 more
	-- instances (glass, scanlines, brackets, conduit) on top of the first set.
	local already = frame:FindFirstChild("SurfaceFX_GlassSheen")
	if already and already:IsA("Frame") then
		return already
	end
	local accent = (opts and opts.Accent) or Color3.fromHex("#48E0FF")
	local useScanlines = if opts and opts.Scanlines ~= nil then opts.Scanlines else true
	local useBrackets = if opts and opts.Brackets ~= nil then opts.Brackets else true
	local useConduit = if opts and opts.Conduit ~= nil then opts.Conduit else true
	local glassAlpha = (opts and opts.GlassAlpha) or 0.78
	local bracketLen = (opts and opts.BracketLength) or 10

	-- Diagonal Smoked Glass Specular Layer
	local glass = Instance.new("Frame")
	glass.Name = "SurfaceFX_GlassSheen"
	glass.Size = UDim2.fromScale(1, 1)
	glass.BackgroundColor3 = WHITE
	glass.BackgroundTransparency = glassAlpha
	glass.BorderSizePixel = 0
	glass.Active = false
	glass.ZIndex = frame.ZIndex
	glass.Parent = frame

	local corner = frame:FindFirstChildOfClass("UICorner")
	if corner then corner:Clone().Parent = glass end

	local grad = Instance.new("UIGradient")
	grad.Rotation = 132
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, WHITE),
		ColorSequenceKeypoint.new(0.35, accent),
		ColorSequenceKeypoint.new(0.65, Color3.fromHex("#090C15")),
		ColorSequenceKeypoint.new(1.0, accent),
	})
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 0.35),
		NumberSequenceKeypoint.new(0.28, 0.85),
		NumberSequenceKeypoint.new(0.75, 0.94),
		NumberSequenceKeypoint.new(1.0, 0.65),
	})
	grad.Parent = glass

	-- Subtle Inner Hairline Rim (machined glass thickness)
	local innerRim = Instance.new("Frame")
	innerRim.Name = "SurfaceFX_InnerRim"
	innerRim.Size = UDim2.new(1, -4, 1, -4)
	innerRim.Position = UDim2.fromOffset(2, 2)
	innerRim.BackgroundTransparency = 1
	innerRim.ZIndex = glass.ZIndex + 1
	innerRim.Parent = frame
	if corner then corner:Clone().Parent = innerRim end

	local rimStroke = Instance.new("UIStroke")
	rimStroke.Color = WHITE
	rimStroke.Thickness = 1
	rimStroke.Transparency = 0.82
	rimStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	rimStroke.Parent = innerRim

	if useScanlines then
		addScanlineWeave(frame, accent, 7)
	end
	if useBrackets then
		addCornerBrackets(frame, accent, bracketLen)
	end
	if useConduit then
		local conduit = Instance.new("Frame")
		conduit.Name = "SurfaceFX_EnergyConduit"
		conduit.AnchorPoint = Vector2.new(0.5, 0)
		conduit.Position = UDim2.new(0.5, 0, 0, 2)
		conduit.Size = UDim2.new(0.58, 0, 0, 2)
		conduit.BackgroundColor3 = accent
		conduit.BackgroundTransparency = 0.12
		conduit.BorderSizePixel = 0
		conduit.ZIndex = frame.ZIndex + 4
		conduit.Parent = frame

		local cg = Instance.new("UIGradient")
		cg.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 0),
			NumberSequenceKeypoint.new(0.75, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		cg.Parent = conduit
	end

	return glass
end

-- 3. Interactive 3D Cursor-Tracking Parallax Tilt + Moving Holographic Specular Glint
function SurfaceFX.AttachTilt3D(target: GuiObject, opts: Tilt3DOptions?): () -> ()
	local maxRot = (opts and opts.MaxRotationDeg) or 3.6
	local parallaxPx = (opts and opts.ParallaxPx) or 7
	local hoverScale = (opts and opts.HoverScale) or 1.045
	local depthChild = opts and opts.DepthChild
	local accent = (opts and opts.Accent) or WHITE

	local sc = target:FindFirstChildOfClass("UIScale")
	if not sc then
		sc = Instance.new("UIScale")
		sc.Scale = 1
		sc.Parent = target
	end

	-- Holographic foil specular glint that slides opposite the mouse cursor!
	local foil = Instance.new("Frame")
	foil.Name = "SurfaceFX_HoloFoil"
	foil.Size = UDim2.fromScale(1, 1)
	foil.BackgroundColor3 = WHITE
	foil.BackgroundTransparency = 1
	foil.BorderSizePixel = 0
	foil.Active = false
	foil.ZIndex = target.ZIndex + 5
	foil.Parent = target

	local corner = target:FindFirstChildOfClass("UICorner")
	if corner then corner:Clone().Parent = foil end

	local foilGrad = Instance.new("UIGradient")
	foilGrad.Rotation = 45
	foilGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0.0, Color3.fromHex("#00F0FF")),
		ColorSequenceKeypoint.new(0.5, WHITE),
		ColorSequenceKeypoint.new(1.0, accent),
	})
	foilGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0.0, 1),
		NumberSequenceKeypoint.new(0.36, 1),
		NumberSequenceKeypoint.new(0.50, 0.58),
		NumberSequenceKeypoint.new(0.64, 1),
		NumberSequenceKeypoint.new(1.0, 1),
	})
	foilGrad.Offset = Vector2.new(-0.8, -0.8)
	foilGrad.Parent = foil

	local baseRot = target.Rotation
	local baseDepthPos = if depthChild then depthChild.Position else nil
	local hovered = false
	local renderConn: RBXScriptConnection? = nil
	-- GuiInset is frame-invariant during a hover; resolve once per MouseEnter
	-- instead of walking the ancestor chain + pcall every rendered frame.
	local hoverInsetX = 0
	local hoverInsetY = 0

	local function refreshHoverInset()
		hoverInsetX = 0
		hoverInsetY = 0
		local sg = target:FindFirstAncestorOfClass("ScreenGui")
		if sg and not (sg :: ScreenGui).IgnoreGuiInset then
			local okInset, topLeft = pcall(function()
				return GuiService:GetGuiInset()
			end)
			if okInset and typeof(topLeft) == "Vector2" then
				hoverInsetX = (topLeft :: Vector2).X
				hoverInsetY = (topLeft :: Vector2).Y
			end
		end
	end

	local function isEnabled(): boolean
		local s = UIStore.Get("Settings")
		if type(s) == "table" and s.ParallaxTilt == false then
			return false
		end
		return true
	end

	local function stopTracking()
		if renderConn then
			renderConn:Disconnect()
			renderConn = nil
		end
		Spring.Target(target, 0.72, 16, { Rotation = baseRot })
		Spring.Target(sc :: UIScale, 0.72, 16, { Scale = 1 })
		foil.BackgroundTransparency = 1
		if depthChild and baseDepthPos and depthChild.Parent then
			Spring.Target(depthChild, 0.72, 16, { Position = baseDepthPos })
		end
	end

	local conns: { RBXScriptConnection } = {}
	table.insert(conns, target.MouseEnter:Connect(function()
		if not isEnabled() then return end
		hovered = true
		Spring.Target(sc :: UIScale, 0.68, 18, { Scale = hoverScale })
		foil.BackgroundTransparency = 0
		refreshHoverInset()
		if not renderConn then
			renderConn = RunService.RenderStepped:Connect(function()
				if not hovered or not target.Parent then
					stopTracking()
					return
				end
				local absPos = target.AbsolutePosition
				local absSize = target.AbsoluteSize
				if absSize.X < 2 or absSize.Y < 2 then return end

				local ok, mPos = pcall(function()
					return UserInputService:GetMouseLocation()
				end)
				if not ok or not mPos then return end

				-- Subtract Roblox Topbar GuiInset (cached per hover; see refreshHoverInset)
				local mx, my = mPos.X - hoverInsetX, mPos.Y - hoverInsetY
				local nx = math.clamp(((mx - absPos.X) / absSize.X) * 2 - 1, -1, 1)
				local ny = math.clamp(((my - absPos.Y) / absSize.Y) * 2 - 1, -1, 1)

				-- Subtle kinetic 3D rotation & moving holo specular reflection
				target.Rotation = baseRot + (nx * ny * maxRot * 0.65) + (nx * maxRot * 0.45)
				foilGrad.Offset = Vector2.new(-nx * 0.65, -ny * 0.65)
				foilGrad.Rotation = 35 + nx * 28

				if depthChild and baseDepthPos and depthChild.Parent then
					depthChild.Position = UDim2.new(
						baseDepthPos.X.Scale,
						baseDepthPos.X.Offset + nx * parallaxPx,
						baseDepthPos.Y.Scale,
						baseDepthPos.Y.Offset + ny * parallaxPx
					)
				end
			end)
		end
	end))

	table.insert(conns, target.MouseLeave:Connect(function()
		hovered = false
		stopTracking()
	end))

	return function()
		hovered = false
		if renderConn then
			renderConn:Disconnect()
			renderConn = nil
		end
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		table.clear(conns)
		if foil.Parent then foil:Destroy() end
	end
end

return SurfaceFX
