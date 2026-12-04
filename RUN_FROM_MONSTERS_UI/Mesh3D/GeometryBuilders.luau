--!strict
--[[
	RUN FROM MONSTERS — Mesh3D/GeometryBuilders.luau (Procedural 3D Part Builders)
	ReplicatedStorage > RUN_FROM_MONSTERS_UI > Mesh3DForge (ModuleScript)

	Procedural 3D geometry engine. Builds every 3D visual from Parts /
	WedgeParts / CornerWedgeParts / Cylinders / Spheres inside ViewportFrames.
	No rbxassetid. No pre-made Studio instances. All geometry is generated.

	Design contract:
	- Every assembly returns a handle with :SetState(), :SetAccent(), :Destroy()
	- Static assemblies are cached and reused (see Forge._cache)
	- Only animated parts get RenderStepped / Tween connections; idle sleeps
	- All connections/tweens are tracked and disposed in :Destroy()
]]

local TweenService = game:GetService("TweenService")

export type AssemblyState = "Default" | "Hover" | "Active" | "Pressed" | "Disabled" | "Loading"
export type IconKind =
	"Gear" | "Coin" | "Crown" | "Runner" | "Monster" | "Lightning" | "Skull"
	| "Cart" | "Claw" | "Tail" | "Beam" | "Pose" | "Player" | "Trophy"
	| "Heart" | "Shield" | "Star" | "Lock" | "Check" | "Cross" | "Arrow"
	| "Eye" | "Fist" | "Bolt" | "Gem" | "Kaiju" | "Trail" | "Emote"

export type PanelVariant = "Cyan" | "Red" | "Gold" | "Purple" | "Neutral" | "Glass"

export type AssemblyHandle = {
	Viewport: ViewportFrame,
	Model: WorldModel,
	Parts: {[string]: BasePart},
	NeonParts: {BasePart},
	AccentParts: {BasePart},
	State: AssemblyState,
	Accent: Color3,
	_Destroyed: boolean,
	SetState: (self: AssemblyHandle, state: AssemblyState) -> (),
	SetAccent: (self: AssemblyHandle, color: Color3) -> (),
	SetVisible: (self: AssemblyHandle, visible: boolean) -> (),
	PlayActivation: (self: AssemblyHandle) -> (),
	Destroy: (self: AssemblyHandle) -> (),
}

local Forge = {}
Forge._cache = {}
Forge._activeTweens = {}
Forge._connections = {}

--// INTERNAL HELPERS -------------------------------------------------------

local function trackTween(tween: Tween): Tween
	Forge._activeTweens[tween] = true
	tween.Completed:Connect(function()
		Forge._activeTweens[tween] = nil
	end)
	return tween
end

local function makePart(
	parent: Instance,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	cframe: CFrame,
	transparency: number?
): BasePart
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = transparency or 0
	part.Parent = parent
	return part
end

local function makeWedge(
	parent: Instance,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	cframe: CFrame
): WedgePart
	local part = Instance.new("WedgePart")
	part.Size = size
	part.Color = color
	part.Material = material
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = parent
	return part
end

local function _makeCornerWedge(
	parent: Instance,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	cframe: CFrame
): CornerWedgePart
	local part = Instance.new("CornerWedgePart")
	part.Size = size
	part.Color = color
	part.Material = material
	part.CFrame = cframe
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Parent = parent
	return part
end

local function addSurfaceLabel(part: BasePart, text: string, color: Color3, size: number)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(256, 256)
	gui.PixelsPerStud = 50
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = color
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Parent = gui
	return label
end

--// VIEWPORT FACTORY -------------------------------------------------------

function Forge.CreateViewport(size: UDim2, fov: number?, bg: Color3?): ViewportFrame
	local vp = Instance.new("ViewportFrame")
	vp.Size = size
	vp.BackgroundColor3 = bg or Color3.fromHex("#0C101A")
	vp.BackgroundTransparency = 0
	vp.BorderSizePixel = 0
	vp.Active = false
	vp.ClipsDescendants = true

	local camera = Instance.new("Camera")
	camera.FieldOfView = fov or 35
	camera.CFrame = CFrame.new(Vector3.new(0, 2.2, 7), Vector3.new(0, 0.4, 0))
	camera.Parent = vp
	vp.CurrentCamera = camera

	local world = Instance.new("WorldModel")
	world.Parent = vp

	-- ViewportFrames have a directional light and ambient, not local PointLights.
	vp.Ambient = Color3.fromRGB(165, 175, 195)
	vp.LightColor = Color3.fromRGB(230, 240, 255)
	vp.LightDirection = Vector3.new(-1, -1, -1)

	return vp
end

function Forge.GetWorldModel(vp: ViewportFrame): WorldModel?
	return vp:FindFirstChildOfClass("WorldModel")
end

function Forge.SetCamera(vp: ViewportFrame, cframe: CFrame, fov: number?)
	local cam = vp.CurrentCamera
	if cam then
		cam.CFrame = cframe
		if fov then
			cam.FieldOfView = fov
		end
	end
end

--// PRIMITIVE BUILDERS -----------------------------------------------------

function Forge.Screw(parent: Instance, cframe: CFrame, size: number?, color: Color3?): BasePart
	local s = size or 0.28
	local c = color or Color3.fromHex("#94A3B8")
	local head = makePart(parent, Enum.PartType.Cylinder, Vector3.new(s * 0.5, s, s), c, Enum.Material.Metal, cframe)
	-- Cross slot (two thin dark boxes)
	local slot1 = makePart(parent, Enum.PartType.Block, Vector3.new(s * 0.7, s * 0.12, s * 0.12), Color3.fromHex("#0A0F1C"), Enum.Material.SmoothPlastic, cframe * CFrame.new(0, 0, s * 0.28))
	local slot2 = makePart(parent, Enum.PartType.Block, Vector3.new(s * 0.12, s * 0.7, s * 0.12), Color3.fromHex("#0A0F1C"), Enum.Material.SmoothPlastic, cframe * CFrame.new(0, 0, s * 0.28))
	slot1.Name = "ScrewSlot"
	slot2.Name = "ScrewSlot"
	return head
end

function Forge.BeveledFrame(parent: Instance, size: Vector3, thickness: number, color: Color3, material: Enum.Material): {BasePart}
	local parts: {BasePart} = {}
	local t = thickness
	local w, h, d = size.X, size.Y, size.Z
	-- Top / Bottom
	table.insert(parts, makePart(parent, Enum.PartType.Block, Vector3.new(w, t, d), color, material, CFrame.new(0, h / 2 - t / 2, 0)))
	table.insert(parts, makePart(parent, Enum.PartType.Block, Vector3.new(w, t, d), color, material, CFrame.new(0, -h / 2 + t / 2, 0)))
	-- Left / Right
	table.insert(parts, makePart(parent, Enum.PartType.Block, Vector3.new(t, h - t * 2, d), color, material, CFrame.new(-w / 2 + t / 2, 0, 0)))
	table.insert(parts, makePart(parent, Enum.PartType.Block, Vector3.new(t, h - t * 2, d), color, material, CFrame.new(w / 2 - t / 2, 0, 0)))
	-- Chamfer wedges at corners
	local cw = t * 1.4
	for _, sx in ipairs({-1, 1}) do
		for _, sy in ipairs({-1, 1}) do
			local wedge = makeWedge(parent, Vector3.new(cw, cw, d), color, material, CFrame.new(sx * (w / 2 - cw / 2), sy * (h / 2 - cw / 2), 0) * CFrame.Angles(0, 0, math.rad(45 * sx * sy)))
			table.insert(parts, wedge)
		end
	end
	return parts
end

function Forge.CornerReinforcements(parent: Instance, size: Vector3, color: Color3): {BasePart}
	local parts: {BasePart} = {}
	local w, h = size.X, size.Y
	local s = 0.55
	for _, sx in ipairs({-1, 1}) do
		for _, sy in ipairs({-1, 1}) do
			local plate = makePart(parent, Enum.PartType.Block, Vector3.new(s, s, size.Z + 0.08), color, Enum.Material.Metal, CFrame.new(sx * (w / 2 - s / 2), sy * (h / 2 - s / 2), 0))
			table.insert(parts, plate)
			Forge.Screw(parent, CFrame.new(sx * (w / 2 - s / 2), sy * (h / 2 - s / 2), size.Z / 2 + 0.06), 0.22, Color3.fromHex("#CBD5E1"))
		end
	end
	return parts
end

function Forge.EnergyChannel(parent: Instance, length: number, color: Color3, y: number): BasePart
	local channel = makePart(parent, Enum.PartType.Block, Vector3.new(length, 0.14, 0.18), color, Enum.Material.Neon, CFrame.new(0, y, 0.55))
	return channel
end

--// ASSEMBLY HANDLE ---------------------------------------------------------

local function newHandle(vp: ViewportFrame, world: WorldModel, parts: {[string]: BasePart}, neon: {BasePart}, accentParts: {BasePart}, accent: Color3): AssemblyHandle
	local ownedTweens: {[Tween]: boolean} = {}
	local handle: AssemblyHandle = {
		Viewport = vp,
		Model = world,
		Parts = parts,
		NeonParts = neon,
		AccentParts = accentParts,
		State = "Default",
		Accent = accent,
		_Destroyed = false,
	} :: any

	function handle:SetState(state: AssemblyState)
		if self._Destroyed then return end
		self.State = state
		local neonBoost = 1
		local zShift = 0
		if state == "Hover" then
			neonBoost = 1.35
			zShift = 0.12
		elseif state == "Pressed" then
			neonBoost = 1.6
			zShift = -0.18
		elseif state == "Active" then
			neonBoost = 1.5
			zShift = 0.06
		elseif state == "Disabled" then
			neonBoost = 0.25
			zShift = -0.05
		elseif state == "Loading" then
			neonBoost = 1.1
		end
		for _, p in ipairs(self.NeonParts) do
			if p and p.Parent then
				-- Neon brightness via Color scale is not available; use Transparency + Material trick:
				-- We store original color in attribute and lerp toward accent.
				local orig = p:GetAttribute("ForgeColor")
				if orig then
					local c = orig :: Color3
					if state == "Disabled" then
						p.Color = c:Lerp(Color3.fromHex("#334155"), 0.7)
					else
						p.Color = c:Lerp(self.Accent, 0.25 * neonBoost)
					end
				end
			end
		end
		-- Subtle forward shift for hover/active (communicates depth, not just color)
		if self.Parts["Front"] and self.Parts["Front"].Parent then
			local front = self.Parts["Front"]
			local base = front:GetAttribute("ForgeBaseCFrame")
			if base then
				local cf = base :: CFrame
				front.CFrame = cf * CFrame.new(0, 0, zShift)
			end
		end
	end

	function handle:SetAccent(color: Color3)
		if self._Destroyed then return end
		self.Accent = color
		for _, p in ipairs(self.AccentParts) do
			if p and p.Parent then
				p.Color = color
			end
		end
		for _, p in ipairs(self.NeonParts) do
			if p and p.Parent then
				p:SetAttribute("ForgeColor", color)
				if self.State ~= "Disabled" then
					p.Color = color
				end
			end
		end
	end

	function handle:SetVisible(visible: boolean)
		if self._Destroyed then return end
		self.Viewport.Visible = visible
	end

	function handle:PlayActivation()
		if self._Destroyed then return end
		-- Quick neon flash + scale pop on the front assembly
		local front = self.Parts["Front"] or self.Parts["Core"]
		if front and front.Parent then
			local base = front:GetAttribute("ForgeBaseCFrame")
			if base then
				local cf = base :: CFrame
				local info = TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
				local t1 = trackTween(TweenService:Create(front, info, {CFrame = cf * CFrame.new(0, 0, 0.35)}))
				ownedTweens[t1] = true
				t1:Play()
				t1.Completed:Connect(function(playbackState)
					ownedTweens[t1] = nil
					if playbackState == Enum.PlaybackState.Completed and not self._Destroyed and front.Parent then
						local t2 = trackTween(TweenService:Create(front, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {CFrame = cf}))
						ownedTweens[t2] = true
						t2.Completed:Connect(function() ownedTweens[t2] = nil end)
						t2:Play()
					end
				end)
			end
		end
		for _, p in ipairs(self.NeonParts) do
			if p and p.Parent then
				p.Transparency = 0
			end
		end
	end

	function handle:Destroy()
		if self._Destroyed then return end
		self._Destroyed = true
		for tween in pairs(ownedTweens) do
			pcall(function() tween:Cancel() end)
		end
		table.clear(ownedTweens)
		self.Viewport:Destroy()
	end

	return handle
end

local function registerNeon(part: BasePart, color: Color3, neonList: {BasePart}, accentList: {BasePart})
	part.Material = Enum.Material.Neon
	part.Color = color
	part:SetAttribute("ForgeColor", color)
	table.insert(neonList, part)
	table.insert(accentList, part)
end

--// PANEL ASSEMBLY --------------------------------------------------------

export type PanelOptions = {
	Size: Vector3?,
	Variant: PanelVariant?,
	Accent: Color3?,
	ShowEnergyLine: boolean?,
	ShowFasteners: boolean?,
	Title: string?,
}

function Forge.MakePanelAssembly(opts: PanelOptions?): AssemblyHandle
	local size = opts and opts.Size or Vector3.new(6, 3.6, 0.6)
	local accent = opts and opts.Accent or Color3.fromHex("#48E0FF")
	local variant: PanelVariant = if opts and opts.Variant then opts.Variant else "Cyan"

	local variantColors: {[PanelVariant]: Color3} = {
		Cyan = Color3.fromHex("#48E0FF"),
		Red = Color3.fromHex("#FF4E5C"),
		Gold = Color3.fromHex("#FFD440"),
		Purple = Color3.fromHex("#B86BFF"),
		Neutral = Color3.fromHex("#94A3B8"),
		Glass = Color3.fromHex("#7DD3FC"),
	}
	if opts and opts.Accent then
		accent = opts.Accent
	elseif variantColors[variant] then
		accent = variantColors[variant]
	end

	local vp = Forge.CreateViewport(UDim2.fromOffset(320, 200), 32, Color3.fromHex("#0C101A"))
	local world = Forge.GetWorldModel(vp) :: WorldModel
	local parts: {[string]: BasePart} = {}
	local neon: {BasePart} = {}
	local accentParts: {BasePart} = {}

	-- Backplate (titanium)
	local back = makePart(world, Enum.PartType.Block, size, Color3.fromHex("#0C101A"), Enum.Material.Metal, CFrame.new(0, 0, -0.15))
	parts["Back"] = back
	-- Beveled frame
	local frameParts = Forge.BeveledFrame(world, size, 0.22, Color3.fromHex("#1A2233"), Enum.Material.Metal)
	parts["Frame"] = frameParts[1]
	-- Recessed inner surface
	local inner = makePart(world, Enum.PartType.Block, Vector3.new(size.X - 0.5, size.Y - 0.5, 0.18), Color3.fromHex("#0A0F1C"), Enum.Material.SmoothPlastic, CFrame.new(0, 0, 0.12))
	parts["Inner"] = inner
	-- Corner reinforcements
	Forge.CornerReinforcements(world, size, Color3.fromHex("#2A3650"))
	-- Top accent strip
	local strip = makePart(world, Enum.PartType.Block, Vector3.new(size.X - 0.6, 0.12, 0.1), accent, Enum.Material.Neon, CFrame.new(0, size.Y / 2 - 0.35, 0.28))
	registerNeon(strip, accent, neon, accentParts)
	parts["AccentStrip"] = strip
	-- Illuminated side channels
	for _, sx in ipairs({-1, 1}) do
		local ch = makePart(world, Enum.PartType.Block, Vector3.new(0.1, size.Y - 0.8, 0.08), accent, Enum.Material.Neon, CFrame.new(sx * (size.X / 2 - 0.3), 0, 0.28))
		registerNeon(ch, accent, neon, accentParts)
	end
	-- Energy line (optional animated)
	if opts and opts.ShowEnergyLine then
		local line = Forge.EnergyChannel(world, size.X - 1.2, accent, -size.Y / 2 + 0.45)
		registerNeon(line, accent, neon, accentParts)
		parts["EnergyLine"] = line
	end
	-- Fasteners
	if not opts or opts.ShowFasteners ~= false then
		for _, sx in ipairs({-1, 1}) do
			Forge.Screw(world, CFrame.new(sx * (size.X / 2 - 0.35), size.Y / 2 - 0.35, 0.32), 0.24)
			Forge.Screw(world, CFrame.new(sx * (size.X / 2 - 0.35), -size.Y / 2 + 0.35, 0.32), 0.24)
		end
	end
	-- Title plate
	if opts and opts.Title and opts.Title ~= "" then
		local plate = makePart(world, Enum.PartType.Block, Vector3.new(2.2, 0.5, 0.1), Color3.fromHex("#162032"), Enum.Material.Metal, CFrame.new(0, size.Y / 2 - 0.35, 0.34))
		parts["TitlePlate"] = plate
		addSurfaceLabel(plate, opts.Title, Color3.fromHex("#F8FAFC"), 14)
	end
	-- Front (for state shifts)
	local front = makePart(world, Enum.PartType.Block, Vector3.new(size.X - 0.7, size.Y - 0.7, 0.08), Color3.fromHex("#101827"), Enum.Material.Glass, CFrame.new(0, 0, 0.24))
	front.Transparency = 0.15
	front:SetAttribute("ForgeBaseCFrame", front.CFrame)
	parts["Front"] = front

	Forge.SetCamera(vp, CFrame.new(0, 0.6, 6.5), 32)
	return newHandle(vp, world, parts, neon, accentParts, accent)
end

--// BUTTON ASSEMBLY -------------------------------------------------------

export type ButtonOptions = {
	Size: Vector3?,
	Accent: Color3?,
	Label: string?,
}

function Forge.MakeButtonAssembly(opts: ButtonOptions?): AssemblyHandle
	local size = opts and opts.Size or Vector3.new(3.2, 1.1, 0.7)
	local accent = opts and opts.Accent or Color3.fromHex("#48E0FF")
	local vp = Forge.CreateViewport(UDim2.fromOffset(200, 90), 30, Color3.fromHex("#0C101A"))
	local world = Forge.GetWorldModel(vp) :: WorldModel
	local parts: {[string]: BasePart} = {}
	local neon: {BasePart} = {}
	local accentParts: {BasePart} = {}

	-- Contact shadow
	local shadow = makePart(world, Enum.PartType.Block, Vector3.new(size.X + 0.3, size.Y + 0.3, 0.05), Color3.fromHex("#000000"), Enum.Material.SmoothPlastic, CFrame.new(0, -0.06, -0.28))
	shadow.Transparency = 0.6
	parts["Shadow"] = shadow
	-- Raised metallic base
	local base = makePart(world, Enum.PartType.Block, size, Color3.fromHex("#1A2233"), Enum.Material.Metal, CFrame.new(0, 0, -0.1))
	parts["Base"] = base
	-- Chamfered frame
	Forge.BeveledFrame(world, size, 0.14, Color3.fromHex("#2A3650"), Enum.Material.Metal)
	-- Recessed center
	local recess = makePart(world, Enum.PartType.Block, Vector3.new(size.X - 0.35, size.Y - 0.35, 0.12), Color3.fromHex("#0A0F1C"), Enum.Material.SmoothPlastic, CFrame.new(0, 0, 0.18))
	parts["Recess"] = recess
	-- Front surface (moves on press)
	local front = makePart(world, Enum.PartType.Block, Vector3.new(size.X - 0.5, size.Y - 0.5, 0.22), Color3.fromHex("#162032"), Enum.Material.Metal, CFrame.new(0, 0, 0.32))
	front:SetAttribute("ForgeBaseCFrame", front.CFrame)
	parts["Front"] = front
	-- Accent illumination strip
	local strip = makePart(world, Enum.PartType.Block, Vector3.new(size.X - 0.7, 0.1, 0.06), accent, Enum.Material.Neon, CFrame.new(0, size.Y / 2 - 0.28, 0.45))
	registerNeon(strip, accent, neon, accentParts)
	-- Side lights
	for _, sx in ipairs({-1, 1}) do
		local s = makePart(world, Enum.PartType.Block, Vector3.new(0.08, size.Y - 0.5, 0.06), accent, Enum.Material.Neon, CFrame.new(sx * (size.X / 2 - 0.22), 0, 0.45))
		registerNeon(s, accent, neon, accentParts)
	end
	if opts and opts.Label and opts.Label ~= "" then
		addSurfaceLabel(front, opts.Label, Color3.fromHex("#F8FAFC"), 14)
	end
	Forge.SetCamera(vp, CFrame.new(0, 0.5, 4.2), 30)
	return newHandle(vp, world, parts, neon, accentParts, accent)
end

--// ICON BUILDERS ---------------------------------------------------------

local function buildGear(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local housing = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.5, 1.6, 1.6), Color3.fromHex("#2A3650"), Enum.Material.Metal, CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(90)))
	parts["Housing"] = housing
	-- Teeth (8)
	for i = 0, 7 do
		local angle = math.rad(i * 45)
		local tooth = makePart(world, Enum.PartType.Block, Vector3.new(0.32, 0.42, 0.5), Color3.fromHex("#3A4A6A"), Enum.Material.Metal, CFrame.new(math.cos(angle) * 0.95, math.sin(angle) * 0.95, 0) * CFrame.Angles(0, 0, angle))
		parts["Tooth" .. i] = tooth
	end
	-- Inner cutout ring
	local ring = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.3, 0.9, 0.9), Color3.fromHex("#0A0F1C"), Enum.Material.SmoothPlastic, CFrame.new(0, 0, 0.28) * CFrame.Angles(0, 0, math.rad(90)))
	parts["Ring"] = ring
	-- Illuminated center
	local core = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.2, 0.5, 0.5), accent, Enum.Material.Neon, CFrame.new(0, 0, 0.42) * CFrame.Angles(0, 0, math.rad(90)))
	registerNeon(core, accent, neon, accentParts)
	parts["Core"] = core
	core:SetAttribute("ForgeBaseCFrame", core.CFrame)
	parts["Front"] = core
	return parts
end

local function buildCoin(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local gold = Color3.fromHex("#FFD440")
	local body = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.45, 1.7, 1.7), gold, Enum.Material.Metal, CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(90)))
	parts["Body"] = body
	-- Raised emblem
	local emblem = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.15, 0.9, 0.9), Color3.fromHex("#FFE873"), Enum.Material.Metal, CFrame.new(0, 0, 0.28) * CFrame.Angles(0, 0, math.rad(90)))
	parts["Emblem"] = emblem
	-- Engraved rings (thin neon gold)
	for i, r in ipairs({0.65, 0.45}) do
		local ring = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.06, r * 2, r * 2), accent, Enum.Material.Neon, CFrame.new(0, 0, 0.36) * CFrame.Angles(0, 0, math.rad(90)))
		registerNeon(ring, accent, neon, accentParts)
		parts["Ring" .. i] = ring
	end
	-- Bevel highlight
	local bevel = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.08, 1.78, 1.78), Color3.fromHex("#FFF3B0"), Enum.Material.Neon, CFrame.new(0, 0, 0.1) * CFrame.Angles(0, 0, math.rad(90)))
	bevel.Transparency = 0.4
	parts["Bevel"] = bevel
	parts["Front"] = emblem
	emblem:SetAttribute("ForgeBaseCFrame", emblem.CFrame)
	return parts
end

local function buildCrown(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local gold = Color3.fromHex("#FFD440")
	local base = makePart(world, Enum.PartType.Block, Vector3.new(1.8, 0.5, 0.6), gold, Enum.Material.Metal, CFrame.new(0, -0.5, 0))
	parts["Base"] = base
	-- Points
	for i, x in ipairs({-0.65, 0, 0.65}) do
		local h = if i == 2 then 0.9 else 0.65
		local pt = makeWedge(world, Vector3.new(0.5, h, 0.6), gold, Enum.Material.Metal, CFrame.new(x, -0.05 + h / 2 - 0.25, 0))
		parts["Point" .. i] = pt
	end
	-- Gems
	local gemColors = {Color3.fromHex("#FF4E5C"), Color3.fromHex("#48E0FF"), Color3.fromHex("#B86BFF")}
	for i, x in ipairs({-0.65, 0, 0.65}) do
		local gem = makePart(world, Enum.PartType.Ball, Vector3.new(0.28, 0.28, 0.28), gemColors[i], Enum.Material.Neon, CFrame.new(x, 0.15, 0.32))
		registerNeon(gem, gemColors[i], neon, accentParts)
		parts["Gem" .. i] = gem
	end
	parts["Front"] = base
	base:SetAttribute("ForgeBaseCFrame", base.CFrame)
	return parts
end

local function buildRunner(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local suit = Color3.fromHex("#162032")
	local torso = makePart(world, Enum.PartType.Block, Vector3.new(0.55, 0.9, 0.35), suit, Enum.Material.SmoothPlastic, CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 0, math.rad(-18)))
	parts["Torso"] = torso
	local head = makePart(world, Enum.PartType.Ball, Vector3.new(0.42, 0.42, 0.42), Color3.fromHex("#F8FAFC"), Enum.Material.SmoothPlastic, CFrame.new(0.25, 0.95, 0))
	parts["Head"] = head
	-- Limbs (cylinders angled for run pose)
	local limbData = {
		{pos = Vector3.new(-0.35, -0.15, 0), ang = math.rad(35)},
		{pos = Vector3.new(0.4, -0.35, 0), ang = math.rad(-40)},
		{pos = Vector3.new(-0.3, 0.55, 0), ang = math.rad(-30)},
		{pos = Vector3.new(0.45, 0.6, 0), ang = math.rad(50)},
	}
	for i, d in ipairs(limbData) do
		local limb = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.18, 0.7, 0.18), suit, Enum.Material.SmoothPlastic, CFrame.new(d.pos) * CFrame.Angles(0, 0, d.ang))
		parts["Limb" .. i] = limb
	end
	-- Energy streaks
	for i = 1, 3 do
		local streak = makePart(world, Enum.PartType.Block, Vector3.new(0.7 - i * 0.12, 0.08, 0.08), accent, Enum.Material.Neon, CFrame.new(-0.7 - i * 0.1, 0.4 - i * 0.18, 0))
		registerNeon(streak, accent, neon, accentParts)
		parts["Streak" .. i] = streak
	end
	parts["Front"] = torso
	torso:SetAttribute("ForgeBaseCFrame", torso.CFrame)
	return parts
end

local function buildMonster(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local obsidian = Color3.fromHex("#1A0A14")
	-- Skull
	local skull = makePart(world, Enum.PartType.Ball, Vector3.new(1.1, 1.0, 1.0), obsidian, Enum.Material.Slate, CFrame.new(0, 0.25, 0))
	parts["Skull"] = skull
	local jaw = makePart(world, Enum.PartType.Block, Vector3.new(0.8, 0.4, 0.7), obsidian, Enum.Material.Slate, CFrame.new(0, -0.35, 0.1))
	parts["Jaw"] = jaw
	-- Horns
	for _, sx in ipairs({-1, 1}) do
		local horn = makeWedge(world, Vector3.new(0.35, 0.7, 0.4), Color3.fromHex("#2A1A2A"), Enum.Material.Slate, CFrame.new(sx * 0.55, 0.75, 0) * CFrame.Angles(0, 0, math.rad(sx * -25)))
		parts["Horn" .. tostring(sx)] = horn
	end
	-- Eyes (crimson neon)
	for _, sx in ipairs({-1, 1}) do
		local eye = makePart(world, Enum.PartType.Ball, Vector3.new(0.22, 0.22, 0.22), Color3.fromHex("#FF4E5C"), Enum.Material.Neon, CFrame.new(sx * 0.28, 0.35, 0.48))
		registerNeon(eye, Color3.fromHex("#FF4E5C"), neon, accentParts)
		parts["Eye" .. tostring(sx)] = eye
	end
	-- Glowing cracks
	for i = 1, 3 do
		local crack = makePart(world, Enum.PartType.Block, Vector3.new(0.06, 0.5 - i * 0.08, 0.06), Color3.fromHex("#FF7A1A"), Enum.Material.Neon, CFrame.new(-0.3 + i * 0.25, -0.05 + i * 0.12, 0.52))
		registerNeon(crack, Color3.fromHex("#FF7A1A"), neon, accentParts)
		parts["Crack" .. i] = crack
	end
	parts["Front"] = skull
	skull:SetAttribute("ForgeBaseCFrame", skull.CFrame)
	return parts
end

local function buildLightning(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	-- Angular bolt from wedges/blocks
	local seg1 = makeWedge(world, Vector3.new(0.5, 0.9, 0.3), accent, Enum.Material.Neon, CFrame.new(0.15, 0.45, 0) * CFrame.Angles(0, 0, math.rad(20)))
	registerNeon(seg1, accent, neon, accentParts)
	parts["Seg1"] = seg1
	local seg2 = makePart(world, Enum.PartType.Block, Vector3.new(0.45, 0.7, 0.3), Color3.fromHex("#FFFFFF"), Enum.Material.Neon, CFrame.new(-0.05, -0.1, 0) * CFrame.Angles(0, 0, math.rad(-15)))
	registerNeon(seg2, Color3.fromHex("#FFFFFF"), neon, accentParts)
	parts["Seg2"] = seg2
	local seg3 = makeWedge(world, Vector3.new(0.5, 0.8, 0.3), accent, Enum.Material.Neon, CFrame.new(-0.2, -0.6, 0) * CFrame.Angles(0, 0, math.rad(160)))
	registerNeon(seg3, accent, neon, accentParts)
	parts["Seg3"] = seg3
	-- Sparks
	for i = 1, 3 do
		local spark = makePart(world, Enum.PartType.Ball, Vector3.new(0.12, 0.12, 0.12), accent, Enum.Material.Neon, CFrame.new(0.5 + i * 0.15, 0.6 - i * 0.2, 0))
		registerNeon(spark, accent, neon, accentParts)
		parts["Spark" .. i] = spark
	end
	parts["Front"] = seg2
	seg2:SetAttribute("ForgeBaseCFrame", seg2.CFrame)
	return parts
end

local function buildSkull(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local bone = Color3.fromHex("#E2E8F0")
	local cranium = makePart(world, Enum.PartType.Ball, Vector3.new(1.0, 0.95, 0.95), bone, Enum.Material.SmoothPlastic, CFrame.new(0, 0.2, 0))
	parts["Cranium"] = cranium
	local jaw = makePart(world, Enum.PartType.Block, Vector3.new(0.7, 0.35, 0.6), bone, Enum.Material.SmoothPlastic, CFrame.new(0, -0.35, 0.05))
	parts["Jaw"] = jaw
	for _, sx in ipairs({-1, 1}) do
		local eye = makePart(world, Enum.PartType.Ball, Vector3.new(0.26, 0.26, 0.26), Color3.fromHex("#0A0F1C"), Enum.Material.SmoothPlastic, CFrame.new(sx * 0.26, 0.3, 0.45))
		parts["Eye" .. tostring(sx)] = eye
		local glow = makePart(world, Enum.PartType.Ball, Vector3.new(0.12, 0.12, 0.12), accent, Enum.Material.Neon, CFrame.new(sx * 0.26, 0.3, 0.55))
		registerNeon(glow, accent, neon, accentParts)
		parts["Glow" .. tostring(sx)] = glow
	end
	parts["Front"] = cranium
	cranium:SetAttribute("ForgeBaseCFrame", cranium.CFrame)
	return parts
end

local function buildCart(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local frame = Color3.fromHex("#2A3650")
	local basket = makePart(world, Enum.PartType.Block, Vector3.new(1.4, 0.7, 0.8), frame, Enum.Material.Metal, CFrame.new(0, 0.35, 0))
	parts["Basket"] = basket
	-- Frame rails
	for _, sx in ipairs({-1, 1}) do
		local rail = makePart(world, Enum.PartType.Block, Vector3.new(0.1, 0.1, 1.0), accent, Enum.Material.Neon, CFrame.new(sx * 0.65, 0.05, 0))
		registerNeon(rail, accent, neon, accentParts)
		parts["Rail" .. tostring(sx)] = rail
	end
	-- Wheels
	for _, sx in ipairs({-1, 1}) do
		local wheel = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.18, 0.4, 0.4), Color3.fromHex("#0A0F1C"), Enum.Material.Metal, CFrame.new(sx * 0.55, -0.35, 0) * CFrame.Angles(0, 0, math.rad(90)))
		parts["Wheel" .. tostring(sx)] = wheel
	end
	parts["Front"] = basket
	basket:SetAttribute("ForgeBaseCFrame", basket.CFrame)
	return parts
end

local function buildClaw(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	for i = 1, 3 do
		local slash = makePart(world, Enum.PartType.Block, Vector3.new(0.18, 1.2 - i * 0.15, 0.1), accent, Enum.Material.Neon, CFrame.new(-0.5 + i * 0.45, 0, 0) * CFrame.Angles(0, 0, math.rad(28)))
		registerNeon(slash, accent, neon, accentParts)
		parts["Slash" .. i] = slash
	end
	parts["Front"] = parts["Slash2"]
	return parts
end

local function buildTail(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local base = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.3, 0.8, 0.3), Color3.fromHex("#1A0A14"), Enum.Material.Slate, CFrame.new(-0.4, 0, 0) * CFrame.Angles(0, 0, math.rad(90)))
	parts["Base"] = base
	local sweep = makeWedge(world, Vector3.new(1.2, 0.4, 0.3), accent, Enum.Material.Neon, CFrame.new(0.3, 0, 0) * CFrame.Angles(0, 0, math.rad(-10)))
	registerNeon(sweep, accent, neon, accentParts)
	parts["Sweep"] = sweep
	parts["Front"] = sweep
	sweep:SetAttribute("ForgeBaseCFrame", sweep.CFrame)
	return parts
end

local function buildBeam(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local core = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.35, 1.4, 0.35), Color3.fromHex("#E0F2FE"), Enum.Material.Neon, CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(90)))
	registerNeon(core, Color3.fromHex("#E0F2FE"), neon, accentParts)
	parts["Core"] = core
	for i = 1, 3 do
		local ring = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.12, 0.7 + i * 0.1, 0.7 + i * 0.1), Color3.fromHex("#1A0A14"), Enum.Material.Metal, CFrame.new(-0.5 + i * 0.4, 0, 0) * CFrame.Angles(0, 0, math.rad(90)))
		parts["Ring" .. i] = ring
	end
	parts["Front"] = core
	core:SetAttribute("ForgeBaseCFrame", core.CFrame)
	return parts
end

local function buildPose(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local body = makePart(world, Enum.PartType.Block, Vector3.new(0.6, 0.9, 0.4), Color3.fromHex("#1A0A14"), Enum.Material.Slate, CFrame.new(0, -0.2, 0))
	parts["Body"] = body
	local head = makePart(world, Enum.PartType.Ball, Vector3.new(0.5, 0.5, 0.5), Color3.fromHex("#1A0A14"), Enum.Material.Slate, CFrame.new(0, 0.5, 0))
	parts["Head"] = head
	-- Crown spikes
	for i, x in ipairs({-0.3, 0, 0.3}) do
		local spike = makeWedge(world, Vector3.new(0.2, 0.4, 0.2), accent, Enum.Material.Neon, CFrame.new(x, 0.85, 0))
		registerNeon(spike, accent, neon, accentParts)
		parts["Spike" .. i] = spike
	end
	-- Activation ring
	local ring = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.08, 1.4, 1.4), accent, Enum.Material.Neon, CFrame.new(0, 0, -0.1) * CFrame.Angles(0, 0, math.rad(90)))
	registerNeon(ring, accent, neon, accentParts)
	parts["Ring"] = ring
	parts["Front"] = body
	body:SetAttribute("ForgeBaseCFrame", body.CFrame)
	return parts
end

local function buildPlayer(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local body = makePart(world, Enum.PartType.Block, Vector3.new(0.5, 0.8, 0.3), Color3.fromHex("#162032"), Enum.Material.SmoothPlastic, CFrame.new(0, 0, 0))
	parts["Body"] = body
	local head = makePart(world, Enum.PartType.Ball, Vector3.new(0.38, 0.38, 0.38), Color3.fromHex("#F8FAFC"), Enum.Material.SmoothPlastic, CFrame.new(0, 0.65, 0))
	parts["Head"] = head
	local ring = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.06, 0.9, 0.9), accent, Enum.Material.Neon, CFrame.new(0, 0, 0.2) * CFrame.Angles(0, 0, math.rad(90)))
	registerNeon(ring, accent, neon, accentParts)
	parts["Ring"] = ring
	parts["Front"] = body
	body:SetAttribute("ForgeBaseCFrame", body.CFrame)
	return parts
end

local function buildTrophy(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}): {[string]: BasePart}
	local parts: {[string]: BasePart} = {}
	local gold = Color3.fromHex("#FFD440")
	local cup = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.5, 0.9, 0.9), gold, Enum.Material.Metal, CFrame.new(0, 0.4, 0))
	parts["Cup"] = cup
	local stem = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.4, 0.25, 0.25), gold, Enum.Material.Metal, CFrame.new(0, -0.15, 0))
	parts["Stem"] = stem
	local base = makePart(world, Enum.PartType.Block, Vector3.new(0.7, 0.2, 0.5), Color3.fromHex("#1A2233"), Enum.Material.Metal, CFrame.new(0, -0.4, 0))
	parts["Base"] = base
	local gem = makePart(world, Enum.PartType.Ball, Vector3.new(0.3, 0.3, 0.3), accent, Enum.Material.Neon, CFrame.new(0, 0.4, 0.5))
	registerNeon(gem, accent, neon, accentParts)
	parts["Gem"] = gem
	parts["Front"] = cup
	cup:SetAttribute("ForgeBaseCFrame", cup.CFrame)
	return parts
end

local function buildGeneric(world: WorldModel, accent: Color3, neon: {BasePart}, accentParts: {BasePart}, kind: string): {[string]: BasePart}
	-- Fallback: distinct silhouette per kind so no placeholder ever appears
	local parts: {[string]: BasePart} = {}
	if kind == "Heart" then
		local left = makePart(world, Enum.PartType.Ball, Vector3.new(0.55, 0.55, 0.3), accent, Enum.Material.Neon, CFrame.new(-0.23, 0.18, 0))
		local right = makePart(world, Enum.PartType.Ball, Vector3.new(0.55, 0.55, 0.3), accent, Enum.Material.Neon, CFrame.new(0.23, 0.18, 0))
		local point = makePart(world, Enum.PartType.Block, Vector3.new(0.65, 0.65, 0.3), accent, Enum.Material.Neon, CFrame.new(0, -0.13, 0) * CFrame.Angles(0, 0, math.rad(45)))
		for i, part in ipairs({left, right, point}) do registerNeon(part, accent, neon, accentParts); parts["Heart" .. i] = part end
		parts["Front"] = point
	elseif kind == "Shield" then
		local s = makePart(world, Enum.PartType.Block, Vector3.new(0.9, 1.1, 0.25), Color3.fromHex("#2A3650"), Enum.Material.Metal, CFrame.new(0, 0, 0))
		parts["Body"] = s
		local core = makePart(world, Enum.PartType.Ball, Vector3.new(0.4, 0.4, 0.2), accent, Enum.Material.Neon, CFrame.new(0, 0.1, 0.2))
		registerNeon(core, accent, neon, accentParts)
		parts["Core"] = core
		parts["Front"] = s
	elseif kind == "Star" then
		local core = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.24, 0.5, 0.5), accent, Enum.Material.Neon, CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0))
		registerNeon(core, accent, neon, accentParts)
		parts["Core"] = core
		for i = 1, 5 do
			local angle = 2 * math.pi * (i - 1) / 5
			local ray = makeWedge(world, Vector3.new(0.33, 0.55, 0.24), accent, Enum.Material.Neon, CFrame.new(math.sin(angle) * 0.34, math.cos(angle) * 0.34, 0) * CFrame.Angles(0, 0, -angle))
			registerNeon(ray, accent, neon, accentParts)
			parts["Ray" .. i] = ray
		end
		parts["Front"] = core
	elseif kind == "Lock" then
		local b = makePart(world, Enum.PartType.Block, Vector3.new(0.8, 0.6, 0.4), Color3.fromHex("#2A3650"), Enum.Material.Metal, CFrame.new(0, -0.2, 0))
		parts["Body"] = b
		local shackle = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.12, 0.7, 0.7), Color3.fromHex("#94A3B8"), Enum.Material.Metal, CFrame.new(0, 0.35, 0) * CFrame.Angles(0, 0, math.rad(90)))
		parts["Shackle"] = shackle
		parts["Front"] = b
	elseif kind == "Check" then
		local disk = makePart(world, Enum.PartType.Cylinder, Vector3.new(0.2, 1.0, 1.0), Color3.fromHex("#162032"), Enum.Material.Metal, CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(90), 0))
		parts["Body"] = disk
		local short = makePart(world, Enum.PartType.Block, Vector3.new(0.45, 0.13, 0.15), accent, Enum.Material.Neon, CFrame.new(-0.19, -0.08, 0.18) * CFrame.Angles(0, 0, math.rad(-40)))
		local long = makePart(world, Enum.PartType.Block, Vector3.new(0.65, 0.13, 0.15), accent, Enum.Material.Neon, CFrame.new(0.12, 0.02, 0.18) * CFrame.Angles(0, 0, math.rad(45)))
		registerNeon(short, accent, neon, accentParts); registerNeon(long, accent, neon, accentParts)
		parts["Short"] = short; parts["Long"] = long; parts["Front"] = disk
	elseif kind == "Fist" then
		local f = makePart(world, Enum.PartType.Block, Vector3.new(0.9, 0.7, 0.7), Color3.fromHex("#162032"), Enum.Material.SmoothPlastic, CFrame.new(0, 0, 0))
		parts["Body"] = f
		for i = 1, 4 do
			local knuckle = makePart(world, Enum.PartType.Ball, Vector3.new(0.22, 0.22, 0.22), accent, Enum.Material.Neon, CFrame.new(-0.3 + i * 0.2, 0.4, 0.2))
			registerNeon(knuckle, accent, neon, accentParts)
			parts["Knuckle" .. i] = knuckle
		end
		parts["Front"] = f
	elseif kind == "Eye" then
		local e = makePart(world, Enum.PartType.Ball, Vector3.new(1.0, 0.6, 0.4), Color3.fromHex("#F8FAFC"), Enum.Material.SmoothPlastic, CFrame.new(0, 0, 0))
		parts["Body"] = e
		local iris = makePart(world, Enum.PartType.Ball, Vector3.new(0.35, 0.35, 0.2), accent, Enum.Material.Neon, CFrame.new(0, 0, 0.25))
		registerNeon(iris, accent, neon, accentParts)
		parts["Iris"] = iris
		parts["Front"] = e
	elseif kind == "Gem" then
		local core = makePart(world, Enum.PartType.Block, Vector3.new(0.52, 0.65, 0.25), accent, Enum.Material.Neon, CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.rad(45)))
		registerNeon(core, accent, neon, accentParts); parts["Core"] = core
		for i = 1, 4 do
			local angle = math.pi / 2 * (i - 1)
			local facet = makeWedge(world, Vector3.new(0.35, 0.5, 0.18), accent:Lerp(Color3.new(1, 1, 1), i * 0.1), Enum.Material.Neon, CFrame.new(math.sin(angle) * 0.22, math.cos(angle) * 0.22, 0.15) * CFrame.Angles(0, 0, -angle))
			registerNeon(facet, accent, neon, accentParts); parts["Facet" .. i] = facet
		end
		parts["Front"] = core
	elseif kind == "Trail" then
		for i = 1, 3 do
			local streak = makePart(world, Enum.PartType.Block, Vector3.new(0.85 - i * 0.12, 0.1, 0.15), accent, Enum.Material.Neon, CFrame.new(-0.08 * i, (i - 2) * 0.22, 0) * CFrame.Angles(0, 0, math.rad(20)))
			registerNeon(streak, accent, neon, accentParts); parts["Streak" .. i] = streak
		end
		local head = makePart(world, Enum.PartType.Ball, Vector3.new(0.3, 0.3, 0.3), Color3.new(1, 1, 1), Enum.Material.Neon, CFrame.new(0.48, 0.22, 0))
		parts["Head"] = head; parts["Front"] = head
	elseif kind == "Cross" or kind == "Arrow" then
		local bar = makePart(world, Enum.PartType.Block, Vector3.new(0.8, 0.15, 0.18), accent, Enum.Material.Neon, CFrame.new())
		local arm1 = makePart(world, Enum.PartType.Block, Vector3.new(0.48, 0.15, 0.18), accent, Enum.Material.Neon, (if kind == "Arrow" then CFrame.new(0.25, 0.16, 0) else CFrame.new()) * CFrame.Angles(0, 0, math.rad(if kind == "Arrow" then -45 else 90)))
		registerNeon(bar, accent, neon, accentParts); registerNeon(arm1, accent, neon, accentParts)
		parts["Body"] = bar; parts["Arm1"] = arm1; parts["Front"] = bar
		if kind == "Arrow" then
			local arm2 = makePart(world, Enum.PartType.Block, Vector3.new(0.48, 0.15, 0.18), accent, Enum.Material.Neon, CFrame.new(0.25, -0.16, 0) * CFrame.Angles(0, 0, math.rad(45)))
			registerNeon(arm2, accent, neon, accentParts); parts["Arm2"] = arm2
		end
	elseif kind == "Emote" then
		local face = makePart(world, Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.4), accent, Enum.Material.SmoothPlastic, CFrame.new())
		parts["Face"] = face; parts["Front"] = face
		for i, x in ipairs({-0.2, 0.2}) do
			local eye = makePart(world, Enum.PartType.Ball, Vector3.new(0.12, 0.16, 0.08), Color3.fromHex("#0A081C"), Enum.Material.SmoothPlastic, CFrame.new(x, 0.15, 0.23))
			parts["Eye" .. i] = eye
		end
		local mouth = makePart(world, Enum.PartType.Block, Vector3.new(0.4, 0.09, 0.08), Color3.fromHex("#0A081C"), Enum.Material.SmoothPlastic, CFrame.new(0, -0.18, 0.24))
		parts["Mouth"] = mouth
	else
		-- Default: layered diamond
		local d = makePart(world, Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), Color3.fromHex("#2A3650"), Enum.Material.Metal, CFrame.new(0, 0, 0))
		parts["Body"] = d
		local core = makePart(world, Enum.PartType.Ball, Vector3.new(0.45, 0.45, 0.45), accent, Enum.Material.Neon, CFrame.new(0, 0, 0.3))
		registerNeon(core, accent, neon, accentParts)
		parts["Core"] = core
		parts["Front"] = d
	end
	local front = parts["Front"]
	if front then
		front:SetAttribute("ForgeBaseCFrame", front.CFrame)
	end
	return parts
end

function Forge.MakeIcon(kind: IconKind, accent: Color3?, size: UDim2?): AssemblyHandle
	local acc = accent or Color3.fromHex("#48E0FF")
	local vp = Forge.CreateViewport(size or UDim2.fromOffset(80, 80), 35, Color3.fromHex("#0C101A"))
	local world = Forge.GetWorldModel(vp) :: WorldModel
	local neon: {BasePart} = {}
	local accentParts: {BasePart} = {}
	local parts: {[string]: BasePart}

	if kind == "Gear" then
		parts = buildGear(world, acc, neon, accentParts)
	elseif kind == "Coin" then
		parts = buildCoin(world, acc, neon, accentParts)
	elseif kind == "Crown" then
		parts = buildCrown(world, acc, neon, accentParts)
	elseif kind == "Runner" then
		parts = buildRunner(world, acc, neon, accentParts)
	elseif kind == "Monster" or kind == "Kaiju" then
		parts = buildMonster(world, acc, neon, accentParts)
	elseif kind == "Lightning" or kind == "Bolt" then
		parts = buildLightning(world, acc, neon, accentParts)
	elseif kind == "Skull" then
		parts = buildSkull(world, acc, neon, accentParts)
	elseif kind == "Cart" then
		parts = buildCart(world, acc, neon, accentParts)
	elseif kind == "Claw" then
		parts = buildClaw(world, acc, neon, accentParts)
	elseif kind == "Tail" then
		parts = buildTail(world, acc, neon, accentParts)
	elseif kind == "Beam" then
		parts = buildBeam(world, acc, neon, accentParts)
	elseif kind == "Pose" then
		parts = buildPose(world, acc, neon, accentParts)
	elseif kind == "Player" then
		parts = buildPlayer(world, acc, neon, accentParts)
	elseif kind == "Trophy" then
		parts = buildTrophy(world, acc, neon, accentParts)
	else
		parts = buildGeneric(world, acc, neon, accentParts, kind)
	end

	Forge.SetCamera(vp, CFrame.new(0, 0.3, 3.2), 35)
	return newHandle(vp, world, parts, neon, accentParts, acc)
end

--// METER ASSEMBLY --------------------------------------------------------

export type MeterOptions = {
	Length: number?,
	Accent: Color3?,
	Segments: number?,
	Vertical: boolean?,
}

function Forge.MakeMeterAssembly(opts: MeterOptions?): AssemblyHandle
	local length = opts and opts.Length or 3.0
	local accent = opts and opts.Accent or Color3.fromHex("#48E0FF")
	local segments = opts and opts.Segments or 10
	local vp = Forge.CreateViewport(UDim2.fromOffset(240, 60), 30, Color3.fromHex("#0C101A"))
	local world = Forge.GetWorldModel(vp) :: WorldModel
	local parts: {[string]: BasePart} = {}
	local neon: {BasePart} = {}
	local accentParts: {BasePart} = {}

	-- Track
	local track = makePart(world, Enum.PartType.Block, Vector3.new(length, 0.35, 0.3), Color3.fromHex("#0A0F1C"), Enum.Material.SmoothPlastic, CFrame.new(0, 0, 0))
	parts["Track"] = track
	-- Frame
	Forge.BeveledFrame(world, Vector3.new(length + 0.3, 0.6, 0.35), 0.08, Color3.fromHex("#1A2233"), Enum.Material.Metal)
	-- Segments
	local segW = (length - 0.2) / segments
	for i = 1, segments do
		local x = -length / 2 + 0.1 + segW * (i - 0.5)
		local seg = makePart(world, Enum.PartType.Block, Vector3.new(segW - 0.04, 0.22, 0.1), Color3.fromHex("#1E293B"), Enum.Material.SmoothPlastic, CFrame.new(x, 0, 0.18))
		seg:SetAttribute("SegmentIndex", i)
		parts["Seg" .. i] = seg
	end
	-- Fill (front, scaled via attribute; UIComponents will toggle segment colors)
	local fill = makePart(world, Enum.PartType.Block, Vector3.new(length - 0.2, 0.22, 0.12), accent, Enum.Material.Neon, CFrame.new(0, 0, 0.2))
	registerNeon(fill, accent, neon, accentParts)
	fill.Transparency = 0.85
	parts["Fill"] = fill
	fill:SetAttribute("ForgeBaseCFrame", fill.CFrame)
	parts["Front"] = fill

	Forge.SetCamera(vp, CFrame.new(0, 0.4, 3.0), 30)
	local handle = newHandle(vp, world, parts, neon, accentParts, accent)

	-- Attach SetFill helper via metatable extension (stored on handle)
	;(handle :: any).SetFill = function(self: AssemblyHandle, fraction: number)
		if self._Destroyed then return end
		fraction = math.clamp(fraction, 0, 1)
		local lit = math.floor(fraction * segments + 0.001)
		for i = 1, segments do
			local seg = self.Parts["Seg" .. i]
			if seg and seg.Parent then
				if i <= lit then
					seg.Color = self.Accent
					seg.Material = Enum.Material.Neon
				else
					seg.Color = Color3.fromHex("#1E293B")
					seg.Material = Enum.Material.SmoothPlastic
				end
			end
		end
		local fillPart = self.Parts["Fill"]
		if fillPart and fillPart.Parent then
			fillPart.Transparency = if fraction > 0 then 0 else 0.85
			-- Scale fill width proportionally (keep left-aligned illusion via offset)
			local w = (length - 0.2) * fraction
			fillPart.Size = Vector3.new(math.max(w, 0.01), 0.22, 0.12)
			fillPart.CFrame = CFrame.new(-length / 2 + 0.1 + w / 2, 0, 0.2)
		end
	end

	return handle
end

--// ABILITY SLOT ASSEMBLY -------------------------------------------------

function Forge.MakeAbilitySlot(accent: Color3?, keyLabel: string?): AssemblyHandle
	local acc = accent or Color3.fromHex("#FF4E5C")
	local vp = Forge.CreateViewport(UDim2.fromOffset(96, 96), 32, Color3.fromHex("#0C101A"))
	local world = Forge.GetWorldModel(vp) :: WorldModel
	local parts: {[string]: BasePart} = {}
	local neon: {BasePart} = {}
	local accentParts: {BasePart} = {}

	-- Recessed frame
	local frame = makePart(world, Enum.PartType.Block, Vector3.new(2.0, 2.0, 0.4), Color3.fromHex("#140A12"), Enum.Material.Slate, CFrame.new(0, 0, -0.1))
	parts["Frame"] = frame
	Forge.BeveledFrame(world, Vector3.new(2.0, 2.0, 0.45), 0.12, Color3.fromHex("#2A1A2A"), Enum.Material.Metal)
	-- Top accent
	local top = makePart(world, Enum.PartType.Block, Vector3.new(1.8, 0.12, 0.1), acc, Enum.Material.Neon, CFrame.new(0, 0.9, 0.2))
	registerNeon(top, acc, neon, accentParts)
	-- Keycap
	local keycap = makePart(world, Enum.PartType.Block, Vector3.new(0.7, 0.5, 0.15), Color3.fromHex("#1A2233"), Enum.Material.Metal, CFrame.new(0, 0.65, 0.25))
	parts["Keycap"] = keycap
	if keyLabel and keyLabel ~= "" then
		addSurfaceLabel(keycap, keyLabel, Color3.fromHex("#F8FAFC"), 12)
	end
	-- Icon core (generic diamond; UIComponents swaps per ability via MakeIcon overlay)
	local core = makePart(world, Enum.PartType.Ball, Vector3.new(0.7, 0.7, 0.3), acc, Enum.Material.Neon, CFrame.new(0, -0.15, 0.25))
	registerNeon(core, acc, neon, accentParts)
	parts["Core"] = core
	core:SetAttribute("ForgeBaseCFrame", core.CFrame)
	parts["Front"] = core
	-- Cooldown overlay (hidden by default)
	local overlay = makePart(world, Enum.PartType.Block, Vector3.new(1.8, 1.8, 0.05), Color3.fromHex("#000000"), Enum.Material.SmoothPlastic, CFrame.new(0, 0, 0.32))
	overlay.Transparency = 1
	parts["CooldownOverlay"] = overlay

	Forge.SetCamera(vp, CFrame.new(0, 0.3, 3.4), 32)
	return newHandle(vp, world, parts, neon, accentParts, acc)
end

--// CACHING ---------------------------------------------------------------

function Forge.GetCachedIcon(kind: IconKind, accent: Color3): AssemblyHandle?
	local key = kind .. "_" .. tostring(accent)
	local bucket = Forge._cache[key]
	if bucket and #bucket > 0 then
		local vp = table.remove(bucket) :: ViewportFrame
		-- Re-wrap cached viewport in a fresh handle (geometry is static)
		local world = Forge.GetWorldModel(vp)
		if world then
			local parts: {[string]: BasePart} = {}
			local neon: {BasePart} = {}
			local accentParts: {BasePart} = {}
			for _, d in ipairs(world:GetDescendants()) do
				if d:IsA("BasePart") then
					parts[d.Name] = d
					if d.Material == Enum.Material.Neon then
						table.insert(neon, d)
						table.insert(accentParts, d)
					end
				end
			end
			return newHandle(vp, world, parts, neon, accentParts, accent)
		end
	end
	return nil
end

function Forge.ReleaseToCache(handle: AssemblyHandle)
	if handle._Destroyed then return end
	local vp = handle.Viewport
	local key = "Generic"
	-- Only cache simple icons; panels/buttons are size-specific and not cached
	if vp.Size == UDim2.fromOffset(80, 80) then
		key = "Icon_80"
	else
		return
	end
	Forge._cache[key] = Forge._cache[key] or {}
	if #Forge._cache[key] < 8 then
		vp.Parent = nil
		table.insert(Forge._cache[key], vp)
		handle._Destroyed = true -- prevent double-destroy
	end
end

--// LIFECYCLE -------------------------------------------------------------

function Forge.DestroyAll()
	for tween, _ in pairs(Forge._activeTweens) do
		pcall(function() tween:Cancel() end)
	end
	table.clear(Forge._activeTweens)
	for _, conn in ipairs(Forge._connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(Forge._connections)
	for key, bucket in pairs(Forge._cache) do
		for _, vp in ipairs(bucket) do
			pcall(function() vp:Destroy() end)
		end
		Forge._cache[key] = nil
	end
end

return Forge
