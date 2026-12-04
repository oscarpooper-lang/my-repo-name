--!strict
--[[
	RUN FROM MONSTERS UI — Mesh3D/ViewportPool.luau
	Pooled ViewportFrame manager with:
	  - Reusable viewport & icon assembly cache (prevents mobile GPU spikes)
	  - Single shared Heartbeat spin scheduler (throttled to 30 Hz when off-focus)
	  - Static-pose freezing for inactive shop previews (`SetFrozen(true)`)
	  - Clean teardown with zero leaked RBXScriptConnections
]]

local RunService = game:GetService("RunService")

export type SpinEntry = {
	Viewport: ViewportFrame,
	RootPart: BasePart?,
	Pivot: WorldModel,
	SpeedDegPerSec: number,
	Focused: boolean,
	Frozen: boolean,
	Angle: number,
	-- Cached orbit radius / camera height, resolved once at registration:
	-- the spin loop only ever wrote these values back, never changed them.
	Dist: number,
	CamY: number,
}

local ViewportPool = {}

local ORIGIN = Vector3.new(0, 0, 0)

local _pool: { ViewportFrame } = {}
local _spinners: { [any]: SpinEntry } = {}
local _spinConn: RBXScriptConnection? = nil
local _focusedAccum = 0
local _unfocusedAccum = 0

local MAX_POOL_SIZE = 24
local UNFOCUSED_INTERVAL = 1 / 30

local function ensureSpinLoop()
	if _spinConn then return end
	_spinConn = RunService.Heartbeat:Connect(function(dt: number)
		local hasAny = false
		_focusedAccum += dt
		_unfocusedAccum += dt
		local runUnfocused = _unfocusedAccum >= UNFOCUSED_INTERVAL
		local unfocusedDt = if runUnfocused then _unfocusedAccum else 0
		if runUnfocused then
			_unfocusedAccum = 0
		end

		for token, entry in pairs(_spinners) do
			if not entry.Viewport.Parent then
				_spinners[token] = nil
				continue
			end
			hasAny = true
			if entry.Frozen or not entry.Viewport.Visible then
				continue
			end
			local stepDt = if entry.Focused then dt else (if runUnfocused then unfocusedDt else 0)
			if stepDt <= 0 then
				continue
			end
			entry.Angle = (entry.Angle + entry.SpeedDegPerSec * stepDt) % 360
			local cam = entry.Viewport.CurrentCamera
			if cam then
				local rad = math.rad(entry.Angle)
				cam.CFrame = CFrame.new(Vector3.new(math.sin(rad) * entry.Dist, entry.CamY, math.cos(rad) * entry.Dist), ORIGIN)
			end
		end

		if not hasAny and _spinConn then
			_spinConn:Disconnect()
			_spinConn = nil
		end
	end)
end

function ViewportPool.Acquire(size: UDim2, fov: number?, bg: Color3?): ViewportFrame
	local vp: ViewportFrame? = table.remove(_pool)
	if vp and not pcall(function() return vp.Name end) then
		vp = nil
	end
	if not vp then
		local created = Instance.new("ViewportFrame")
		created.BorderSizePixel = 0
		created.LightColor = Color3.fromRGB(235, 245, 255)
		created.Ambient = Color3.fromRGB(165, 180, 210)
		created.LightDirection = Vector3.new(-1, -1.5, -1)

		local world = Instance.new("WorldModel")
		world.Name = "World"
		world.Parent = created

		local cam = Instance.new("Camera")
		cam.Name = "Cam"
		cam.Parent = created
		created.CurrentCamera = cam
		vp = created
	end

	local frame = vp :: ViewportFrame
	frame.Name = "PooledViewport"
	frame.Size = size
	frame.BackgroundTransparency = if bg then 0 else 1
	if bg then
		frame.BackgroundColor3 = bg
	end
	frame.Visible = true
	local cam = frame.CurrentCamera
	if cam then
		cam.FieldOfView = fov or 36
		cam.CFrame = CFrame.new(Vector3.new(0, 0.8, 6.2), Vector3.new(0, 0, 0))
	end
	return frame
end

function ViewportPool.Release(vp: ViewportFrame)
	if not vp then return end
	-- Unregister any active spinner on this viewport
	for token, entry in pairs(_spinners) do
		if entry.Viewport == vp then
			_spinners[token] = nil
		end
	end
	local world = vp:FindFirstChildOfClass("WorldModel")
	if world then
		for _, c in ipairs(world:GetChildren()) do
			c:Destroy()
		end
	end
	vp.Parent = nil
	vp.Visible = false
	if #_pool < MAX_POOL_SIZE then
		table.insert(_pool, vp)
	else
		vp:Destroy()
	end
end

function ViewportPool.RegisterSpin(vp: ViewportFrame, speedDegPerSec: number?, focused: boolean?): {
	SetFocused: (self: any, f: boolean) -> (),
	SetFrozen: (self: any, frozen: boolean) -> (),
	Disconnect: (self: any) -> (),
}
	local token = newproxy(false)
	local world = vp:FindFirstChildOfClass("WorldModel") or Instance.new("WorldModel")
	local cam = vp.CurrentCamera
	local dist = if cam then cam.CFrame.Position.Magnitude else 0
	if dist < 0.5 then dist = 6 end
	local entry: SpinEntry = {
		Viewport = vp,
		RootPart = nil,
		Pivot = world,
		SpeedDegPerSec = speedDegPerSec or 32,
		Focused = focused == true,
		Frozen = false,
		Angle = 0,
		Dist = dist,
		CamY = if cam then cam.CFrame.Position.Y else 0,
	}
	_spinners[token] = entry
	ensureSpinLoop()

	return {
		SetFocused = function(_self, f: boolean)
			entry.Focused = f
		end,
		SetFrozen = function(_self, frozen: boolean)
			entry.Frozen = frozen
		end,
		Disconnect = function()
			_spinners[token] = nil
			if next(_spinners) == nil and _spinConn then
				_spinConn:Disconnect()
				_spinConn = nil
			end
		end,
	}
end

function ViewportPool.FreezeInactive(activeViewport: ViewportFrame?)
	for _, entry in pairs(_spinners) do
		local isActive = (activeViewport ~= nil and entry.Viewport == activeViewport)
		entry.Focused = isActive
		entry.Frozen = not isActive
	end
end

function ViewportPool.DestroyAll()
	if _spinConn then
		_spinConn:Disconnect()
		_spinConn = nil
	end
	table.clear(_spinners)
	for _, vp in ipairs(_pool) do
		pcall(function() vp:Destroy() end)
	end
	table.clear(_pool)
end

return ViewportPool
