--!strict
--[[
	RUN FROM MONSTERS UI — Core/PerspectiveRig.luau
	AAA 3D Curved Visor & Camera-Coupled Diegetic HUD Projection Engine.

	How it achieves REAL 3D perspective in Roblox:
	  - Mounts interactive SurfaceGuis onto invisible, non-collidable, camera-locked 3D Parts
	    inside workspace.CurrentCamera, angled in 3D space (yaw/pitch/roll) to form a curved
	    tactical helmet visor around the player's peripheral vision.
	  - Drives 6-DOF second-order spring physics every RenderStep:
	      * Camera angular-velocity look-lag (HUD trails fast mouse flicks & settles smoothly)
	      * Strafe / Wall-Run / Slide banking roll (horizon tilts with parkour momentum)
	      * Breathing & footstep bob + high-speed tunnel-vision Z-pull
	      * Physical 3D recoil impulses on Damage, Kaiju Stomp, Roar, Atomic Beam & Dash
	  - Automatically falls back to the view's native 2D ScreenGui host when:
	      * Settings.PerspectiveHUD is false
	      * InputMode == "Touch" (preserves direct 2D touch ergonomics)
	      * workspace.CurrentCamera is unavailable (e.g. offline test harness)
]]

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local UIStore = require(script.Parent:WaitForChild("UIStore"))
local SafeZone = require(script.Parent:WaitForChild("SafeZone"))

export type SlotPreset = "BottomLeft" | "BottomCenter" | "BottomRight" | "TopCenter" | "CenterModal"

export type MountOptions = {
	Slot: SlotPreset,
	CanvasSize: Vector2,
	FallbackParent: Instance,
	FallbackPosition: UDim2?,
	FallbackAnchorPoint: Vector2?,
	FallbackSize: UDim2?,
	Distance: number?,
	YawDeg: number?,
	PitchDeg: number?,
	RollDeg: number?,
	ScreenAnchor: Vector2?, -- Normalized [-1..1] X, [-1..1] Y on frustum plane
	Interactive: boolean?,
	MouseParallaxDeg: number?,
}

export type MountedSlotHandle = {
	SetEnabled: (self: MountedSlotHandle, enabled: boolean) -> (),
	SetVisible: (self: MountedSlotHandle, visible: boolean) -> (),
	RefreshMode: (self: MountedSlotHandle) -> (),
	Destroy: (self: MountedSlotHandle) -> (),
}

type SlotRecord = {
	Id: string,
	Content: GuiObject,
	Options: MountOptions,
	Part: Part?,
	SurfaceGui: SurfaceGui?,
	Enabled: boolean,
	Is3D: boolean,
	BaseYaw: number,
	BasePitch: number,
	BaseRoll: number,
	BaseAnchor: Vector2,
	Distance: number,
	CanvasSize: Vector2,
	MouseParallaxDeg: number,
	SavedScale: number?,
}

local PerspectiveRig = {}

local PRESETS: { [SlotPreset]: { Anchor: Vector2, Yaw: number, Pitch: number, Roll: number, Dist: number, MouseParallax: number } } = {
	BottomLeft   = { Anchor = Vector2.new(-0.68, -0.68), Yaw =  17, Pitch =   7, Roll = -2.2, Dist = 2.65, MouseParallax = 1.8 },
	BottomCenter = { Anchor = Vector2.new( 0.00, -0.73), Yaw =   0, Pitch =  10, Roll =  0.0, Dist = 2.55, MouseParallax = 1.2 },
	BottomRight  = { Anchor = Vector2.new( 0.72, -0.68), Yaw = -19, Pitch =   7, Roll =  2.2, Dist = 2.65, MouseParallax = 1.8 },
	TopCenter    = { Anchor = Vector2.new( 0.00,  0.80), Yaw =   0, Pitch =  -8, Roll =  0.0, Dist = 2.70, MouseParallax = 0.8 },
	CenterModal  = { Anchor = Vector2.new( 0.00,  0.00), Yaw =   0, Pitch =   0, Roll =  0.0, Dist = 2.40, MouseParallax = 5.5 },
}

local _rigFolder: Folder? = nil
local _slots: { [string]: SlotRecord } = {}
local _slotCounter = 0
local _initialized = false
local _boundName = "RFM_PerspectiveRig_3D"
local _conns: { RBXScriptConnection } = {}
local _unsubs: { { Disconnect: () -> () } } = {}

-- 6-DOF Spring State (Position offset in studs, Rotation offset in degrees)
local _posOffset = Vector3.zero
local _posVel = Vector3.zero
local _rotOffset = Vector3.zero -- X=Pitch, Y=Yaw, Z=Roll (degrees)
local _rotVel = Vector3.zero

local _lastCamLook = Vector3.new(0, 0, -1)
local _lastCamRight = Vector3.new(1, 0, 0)
local _hasLastCam = false

local _movementState = "IDLE"
local _movementSpeed = 0
local _bobTime = 0

local function shouldUse3D(): boolean
	local cam = workspace.CurrentCamera
	if not cam then
		return false
	end
	local settings = UIStore.Get("Settings")
	if type(settings) == "table" and settings.PerspectiveHUD == false then
		return false
	end
	if SafeZone.GetInputMode() == "Touch" then
		return false
	end
	return true
end

local function ensureRigFolder(): Folder?
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	if _rigFolder and _rigFolder.Parent == cam then
		return _rigFolder
	end
	if _rigFolder then
		_rigFolder:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = "RFM_PerspectiveVisorRig"
	folder.Parent = cam
	_rigFolder = folder
	return folder
end

local function createSurfacePart(slotId: string, canvasSize: Vector2, interactive: boolean): (Part, SurfaceGui)
	local p = Instance.new("Part")
	p.Name = "VisorSlot_" .. slotId
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 0.02)

	local sg = Instance.new("SurfaceGui")
	sg.Name = "VisorGui_" .. slotId
	sg.Face = Enum.NormalId.Front
	sg.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sg.CanvasSize = canvasSize
	sg.AlwaysOnTop = true
	sg.LightInfluence = 0
	sg.Brightness = 1.25
	sg.ClipsDescendants = false
	sg.ResetOnSpawn = false
	sg.ZOffset = 1
	sg.Active = interactive
	sg.Adornee = p

	local player = Players.LocalPlayer
	local playerGui = if player then player:FindFirstChildOfClass("PlayerGui") else nil
	sg.Parent = playerGui or p

	local folder = ensureRigFolder()
	if folder then
		p.Parent = folder
	end

	return p, sg
end

local function applySlotMode(rec: SlotRecord)
	local want3D = shouldUse3D()
	if want3D == rec.Is3D then
		if rec.SurfaceGui then
			rec.SurfaceGui.Enabled = rec.Enabled
		end
		return
	end

	if want3D then
		local part, sg = createSurfacePart(rec.Id, rec.CanvasSize, rec.Options.Interactive ~= false)
		rec.Part = part
		rec.SurfaceGui = sg
		sg.Enabled = rec.Enabled

		local uiScale = rec.Content:FindFirstChildOfClass("UIScale")
		if uiScale then
			rec.SavedScale = uiScale.Scale
			uiScale.Scale = 1
		end
		rec.Content.AnchorPoint = Vector2.new(0.5, 0.5)
		rec.Content.Position = UDim2.fromScale(0.5, 0.5)
		rec.Content.Size = UDim2.fromOffset(rec.CanvasSize.X, rec.CanvasSize.Y)
		rec.Content.Parent = sg
		rec.Is3D = true
	else
		-- Clean fallback to 2D ScreenGui host
		local uiScale = rec.Content:FindFirstChildOfClass("UIScale")
		if uiScale and rec.SavedScale ~= nil then
			uiScale.Scale = rec.SavedScale
		end
		rec.Content.Parent = rec.Options.FallbackParent
		if rec.Options.FallbackAnchorPoint then
			rec.Content.AnchorPoint = rec.Options.FallbackAnchorPoint
		end
		if rec.Options.FallbackPosition then
			rec.Content.Position = rec.Options.FallbackPosition
		end
		if rec.Options.FallbackSize then
			rec.Content.Size = rec.Options.FallbackSize
		end
		if rec.SurfaceGui then
			rec.SurfaceGui:Destroy()
			rec.SurfaceGui = nil
		end
		if rec.Part then
			rec.Part:Destroy()
			rec.Part = nil
		end
		rec.Is3D = false
	end
end

-- Critically/under-damped second-order spring integrator for Vector3
local function stepSpringVec3(
	current: Vector3,
	velocity: Vector3,
	target: Vector3,
	stiffness: number,
	damping: number,
	dt: number
): (Vector3, Vector3)
	local accel = (target - current) * stiffness - velocity * damping
	local nextVel = velocity + accel * dt
	local nextPos = current + nextVel * dt
	return nextPos, nextVel
end

-- Cached HumanoidRootPart, refreshed only when the character changes, so the
-- per-frame update never walks Character/FindFirstChild while settled.
local _hrpChar: Model? = nil
local _hrpCache: BasePart? = nil

local function updateRig(dt: number)
	local clampedDt = math.min(dt, 1 / 20)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	-- Nothing mounted in 3D (touch mode, 2D fallback, all slots hidden):
	-- skip the spring math, mouse probe and frustum loop entirely.
	local any3D = false
	for _, slot in pairs(_slots) do
		if slot.Is3D and slot.Enabled then
			any3D = true
			break
		end
	end
	if not any3D then
		_hasLastCam = false
		return
	end

	local camCF = cam.CFrame
	local look = camCF.LookVector
	local right = camCF.RightVector

	-- 1. Compute angular look-lag impulse from camera rotation delta
	local targetRot = Vector3.zero
	local targetPos = Vector3.zero

	if _hasLastCam then
		local deltaLook = look - _lastCamLook
		local yawDelta = deltaLook:Dot(right)
		local pitchDelta = deltaLook:Dot(camCF.UpVector)
		-- Inject subtle opposite inertia so HUD trails rapid mouse flicks
		_rotVel += Vector3.new(-pitchDelta * 190, yawDelta * 220, -yawDelta * 85)
		_posVel += Vector3.new(-yawDelta * 1.4, -pitchDelta * 1.1, 0)
	end
	_lastCamLook = look
	_lastCamRight = right
	_hasLastCam = true

	-- 2. Movement & parkour banking / tunnel-vision Z-pull
	local speedAlpha = math.clamp(_movementSpeed / 52, 0, 1)
	local bankRoll = 0
	if _movementState == "WALL_RUN" then
		bankRoll = 6.5
	elseif _movementState == "SLIDE" then
		bankRoll = -3.8
		targetPos += Vector3.new(0, -0.045, 0.08)
	elseif _movementState == "DODGE" then
		bankRoll = 4.2
	end

	-- Character lateral strafe banking from real HumanoidRootPart velocity if available
	local player = Players.LocalPlayer
	local char = if player then player.Character else nil
	if char ~= _hrpChar then
		_hrpChar = char
		local found = if char then char:FindFirstChild("HumanoidRootPart") else nil
		if found and found:IsA("BasePart") then
			_hrpCache = found
		else
			_hrpCache = nil
		end
	end
	local hrp = _hrpCache
	if hrp and not hrp.Parent then
		_hrpCache = nil
		hrp = nil
	end
	if hrp then
		local vel = hrp.AssemblyLinearVelocity
		local lateral = vel:Dot(right)
		local forward = vel:Dot(look)
		bankRoll += math.clamp(-lateral * 0.14, -5.5, 5.5)
		targetPos += Vector3.new(0, 0, math.clamp(forward * 0.0022, -0.05, 0.11))
	end

	-- Breathing / sprinting micro-bob
	_bobTime += clampedDt * (1.8 + speedAlpha * 7.5)
	local bobY = math.sin(_bobTime) * (0.004 + speedAlpha * 0.012)
	local bobX = math.cos(_bobTime * 0.5) * (0.002 + speedAlpha * 0.008)

	targetPos += Vector3.new(bobX, bobY, speedAlpha * 0.085)
	targetRot += Vector3.new(-speedAlpha * 1.8, 0, bankRoll)

	-- 3. Step 6-DOF springs
	_posOffset, _posVel = stepSpringVec3(_posOffset, _posVel, targetPos, 110, 15, clampedDt)
	_rotOffset, _rotVel = stepSpringVec3(_rotOffset, _rotVel, targetRot, 125, 16, clampedDt)

	-- Clamp extreme excursions so HUD never leaves viewport
	_posOffset = Vector3.new(
		math.clamp(_posOffset.X, -0.22, 0.22),
		math.clamp(_posOffset.Y, -0.18, 0.18),
		math.clamp(_posOffset.Z, -0.25, 0.25)
	)
	_rotOffset = Vector3.new(
		math.clamp(_rotOffset.X, -12, 12),
		math.clamp(_rotOffset.Y, -14, 14),
		math.clamp(_rotOffset.Z, -12, 12)
	)

	-- 4. Normalized cursor parallax [-1..1]
	local vp = cam.ViewportSize
	local mouseNorm = Vector2.zero
	if vp.X > 1 and vp.Y > 1 then
		local ok, mPos = pcall(function()
			return UserInputService:GetMouseLocation()
		end)
		if ok and mPos then
			mouseNorm = Vector2.new(
				math.clamp((mPos.X / vp.X) * 2 - 1, -1, 1),
				math.clamp((mPos.Y / vp.Y) * 2 - 1, -1, 1)
			)
		end
	end

	local fovRad = math.rad(cam.FieldOfView)
	local aspect = if vp.Y > 0 then (vp.X / vp.Y) else (16 / 9)
	local tanHalfFov = math.tan(fovRad * 0.5)

	-- 5. Position every active 3D slot on the camera frustum
	for _, rec in pairs(_slots) do
		if rec.Is3D and rec.Part and rec.SurfaceGui then
			rec.SurfaceGui.Enabled = rec.Enabled
			if rec.Enabled then
				local dist = rec.Distance - _posOffset.Z
				local halfH = dist * tanHalfFov
				local halfW = halfH * aspect

				-- Scale physical Part size to match pixel canvas proportionally to viewport
				local pxToStud = (halfH * 2) / math.max(1, vp.Y)
				local partW = rec.CanvasSize.X * pxToStud
				local partH = rec.CanvasSize.Y * pxToStud
				rec.Part.Size = Vector3.new(partW, partH, 0.02)

				local anchorX = rec.BaseAnchor.X * halfW + _posOffset.X
				local anchorY = rec.BaseAnchor.Y * halfH + _posOffset.Y

				-- Dynamic inward curve intensifies slightly with speed
				local speedCurve = 1 + speedAlpha * 0.22
				local yaw = math.rad(rec.BaseYaw * speedCurve + _rotOffset.Y + mouseNorm.X * rec.MouseParallaxDeg)
				local pitch = math.rad(rec.BasePitch + _rotOffset.X - mouseNorm.Y * rec.MouseParallaxDeg * 0.65)
				local roll = math.rad(rec.BaseRoll + _rotOffset.Z)

				-- Local offset in front of camera (-Z is forward in Roblox)
				-- Apply YXZ orientation in camera space first, then flip 180 deg around local Y so Front (-Z) faces camera (+Z) cleanly without inverting pitch/roll
				local localCF = CFrame.new(anchorX, anchorY, -dist)
					* CFrame.fromEulerAnglesYXZ(pitch, yaw, roll)
					* CFrame.Angles(0, math.pi, 0)

				rec.Part.CFrame = camCF * localCF
			end
		end
	end
end

function PerspectiveRig.Init()
	if _initialized then
		return
	end
	_initialized = true
	ensureRigFolder()

	pcall(function()
		RunService:BindToRenderStep(_boundName, Enum.RenderPriority.Camera.Value + 5, updateRig)
	end)
	table.insert(_conns, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		_hasLastCam = false
		local folder = ensureRigFolder()
		if folder then
			for _, rec in pairs(_slots) do
				if rec.Part and rec.Part.Parent ~= folder then
					rec.Part.Parent = folder
				end
			end
		end
		PerspectiveRig.RefreshAll()
	end))

	table.insert(_unsubs, UIStore.OnChange("Settings", function()
		PerspectiveRig.RefreshAll()
	end))
	table.insert(_unsubs, UIStore.OnChange("InputMode", function()
		PerspectiveRig.RefreshAll()
	end))
	table.insert(_unsubs, UIStore.OnChange("MovementState", function(st)
		_movementState = tostring(st or "IDLE")
	end, true))
	table.insert(_unsubs, UIStore.OnChange("MovementSpeed", function(spd)
		_movementSpeed = tonumber(spd) or 0
	end, true))
end

function PerspectiveRig.Mount(content: GuiObject, opts: MountOptions): MountedSlotHandle
	_slotCounter += 1
	local id = string.format("%s_%d", opts.Slot, _slotCounter)
	local preset = PRESETS[opts.Slot] or PRESETS.BottomLeft

	local rec: SlotRecord = {
		Id = id,
		Content = content,
		Options = opts,
		Part = nil,
		SurfaceGui = nil,
		Enabled = true,
		Is3D = false,
		BaseYaw = if opts.YawDeg ~= nil then opts.YawDeg else preset.Yaw,
		BasePitch = if opts.PitchDeg ~= nil then opts.PitchDeg else preset.Pitch,
		BaseRoll = if opts.RollDeg ~= nil then opts.RollDeg else preset.Roll,
		BaseAnchor = opts.ScreenAnchor or preset.Anchor,
		Distance = opts.Distance or preset.Dist,
		CanvasSize = opts.CanvasSize,
		MouseParallaxDeg = if opts.MouseParallaxDeg ~= nil then opts.MouseParallaxDeg else preset.MouseParallax,
	}

	_slots[id] = rec
	applySlotMode(rec)

	return {
		SetEnabled = function(_self, enabled: boolean)
			rec.Enabled = enabled
			if rec.SurfaceGui then
				rec.SurfaceGui.Enabled = enabled
			end
			rec.Content.Visible = enabled
		end,
		SetVisible = function(_self, visible: boolean)
			rec.Enabled = visible
			if rec.SurfaceGui then
				rec.SurfaceGui.Enabled = visible
			end
			rec.Content.Visible = visible
		end,
		RefreshMode = function(_self)
			applySlotMode(rec)
		end,
		Destroy = function(_self)
			_slots[id] = nil
			if rec.SurfaceGui then
				rec.SurfaceGui:Destroy()
				rec.SurfaceGui = nil
			end
			if rec.Part then
				rec.Part:Destroy()
				rec.Part = nil
			end
		end,
	}
end

-- Physical 3D impulse (recoil/jolt) on combat events (Damage, Stomp, Roar, Beam, Dash)
function PerspectiveRig.AddImpulse(posImpulse: Vector3, rotImpulseDeg: Vector3?)
	_posVel += posImpulse
	if rotImpulseDeg then
		_rotVel += rotImpulseDeg
	end
end

function PerspectiveRig.SetMovementState(state: string, speed: number)
	_movementState = state
	_movementSpeed = speed
end

function PerspectiveRig.RefreshAll()
	for _, rec in pairs(_slots) do
		applySlotMode(rec)
	end
end

function PerspectiveRig.Is3DActive(): boolean
	return shouldUse3D()
end

function PerspectiveRig.Destroy()
	if not _initialized then
		return
	end
	_initialized = false
	pcall(function()
		RunService:UnbindFromRenderStep(_boundName)
	end)
	for _, c in ipairs(_conns) do
		c:Disconnect()
	end
	table.clear(_conns)
	for _, u in ipairs(_unsubs) do
		u:Disconnect()
	end
	table.clear(_unsubs)
	for id, rec in pairs(_slots) do
		if rec.SurfaceGui then rec.SurfaceGui:Destroy() end
		if rec.Part then rec.Part:Destroy() end
		_slots[id] = nil
	end
	if _rigFolder then
		_rigFolder:Destroy()
		_rigFolder = nil
	end
	_hasLastCam = false
end

return PerspectiveRig
