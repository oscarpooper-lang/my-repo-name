--!strict
--[[
	RUN FROM MONSTERS UI — Core/Spring.luau
	Hooke's Law spring physics solver (single shared RenderStepped loop).
	Drives spring-first interactive motion across UIScale, Position, Size, Rotation, and Color3.
	Standard hover preset: damping = 0.72, frequency = 18.
]]

local RunService = game:GetService("RunService")

type SpringEntry = {
	Target: any,
	Pos: any,
	Vel: any,
	Damping: number,
	Freq: number,
}

local Spring = {}

Spring.Presets = {
	Hover = { Damping = 0.72, Frequency = 18 },
	Press = { Damping = 0.75, Frequency = 24 },
	Modal = { Damping = 0.68, Frequency = 14 },
	Snap  = { Damping = 0.80, Frequency = 22 },
	Slam  = { Damping = 0.52, Frequency = 12 },
}

local _active: { [Instance]: { [string]: SpringEntry } } = {}
local _missed: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any
local _conn: RBXScriptConnection? = nil

local function stepScalar(p: number, v: number, t: number, d: number, f: number, dt: number): (number, number, boolean)
	local w = f * 2 * math.pi
	-- Semi-implicit Euler with sub-stepping for high-frequency stability (freq >= 14)
	local steps = if f >= 14 then 2 else 1
	local h = dt / steps
	local cp, cv = p, v
	for _ = 1, steps do
		local accel = -w * w * (cp - t) - 2 * d * w * cv
		cv += accel * h
		cp += cv * h
	end
	local settled = math.abs(cp - t) < 0.002 and math.abs(cv) < 0.005
	return if settled then t else cp, if settled then 0 else cv, settled
end

-- Velocity tables are updated in place: zero per-frame table allocations.
local function stepUDim2(p: UDim2, v: { number }, t: UDim2, d: number, f: number, dt: number): (UDim2, boolean)
	local xs, nvx1, s1 = stepScalar(p.X.Scale, v[1], t.X.Scale, d, f, dt)
	local xo, nvx2, s2 = stepScalar(p.X.Offset, v[2], t.X.Offset, d, f, dt)
	local ys, nvy1, s3 = stepScalar(p.Y.Scale, v[3], t.Y.Scale, d, f, dt)
	local yo, nvy2, s4 = stepScalar(p.Y.Offset, v[4], t.Y.Offset, d, f, dt)
	v[1], v[2], v[3], v[4] = nvx1, nvx2, nvy1, nvy2
	return UDim2.new(xs, xo, ys, yo), (s1 and s2 and s3 and s4)
end

local function stepColor3(p: Color3, v: { number }, t: Color3, d: number, f: number, dt: number): (Color3, boolean)
	local r, nvr, s1 = stepScalar(p.R, v[1], t.R, d, f, dt)
	local g, nvg, s2 = stepScalar(p.G, v[2], t.G, d, f, dt)
	local b, nvb, s3 = stepScalar(p.B, v[3], t.B, d, f, dt)
	v[1], v[2], v[3] = nvr, nvg, nvb
	return Color3.new(math.clamp(r, 0, 1), math.clamp(g, 0, 1), math.clamp(b, 0, 1)), (s1 and s2 and s3)
end

local function ensureLoop()
	if _conn then return end
	_conn = RunService.RenderStepped:Connect(function(dt: number)
		local clamped = math.min(dt, 1 / 30)
		local anyLeft = false
		for inst, props in pairs(_active) do
			if not inst.Parent then
				-- Grace window: PerspectiveRig 2D/3D mount swaps briefly leave
				-- content parentless. Only drop after 3 consecutive parentless
				-- frames so in-flight springs survive the move.
				local miss = (_missed[inst] or 0) + 1
				if miss > 3 then
					_active[inst] = nil
					_missed[inst] = nil
				else
					_missed[inst] = miss
					anyLeft = true
				end
				continue
			end
			_missed[inst] = nil
			-- Single hoisted untyped alias: avoids statement-leading `(inst :: any)`
			-- (ambiguous-syntax parse error) and one cast per property write.
			local writeTarget: any = inst
			local instHas = false
			for prop, entry in pairs(props) do
				local settled = true
				if type(entry.Target) == "number" then
					local np, nv, s = stepScalar(entry.Pos, entry.Vel, entry.Target, entry.Damping, entry.Freq, clamped)
					entry.Pos, entry.Vel, settled = np, nv, s
					writeTarget[prop] = np
				elseif typeof(entry.Target) == "UDim2" then
					local np, s = stepUDim2(entry.Pos, entry.Vel, entry.Target, entry.Damping, entry.Freq, clamped)
					entry.Pos, settled = np, s
					writeTarget[prop] = np
				elseif typeof(entry.Target) == "Color3" then
					local np, s = stepColor3(entry.Pos, entry.Vel, entry.Target, entry.Damping, entry.Freq, clamped)
					entry.Pos, settled = np, s
					writeTarget[prop] = np
				end
				if settled then
					props[prop] = nil
				else
					instHas = true
					anyLeft = true
				end
			end
			if not instHas then
				_active[inst] = nil
			end
		end
		if not anyLeft and _conn then
			_conn:Disconnect()
			_conn = nil
		end
	end)
end

function Spring.Target(inst: Instance, damping: number, frequency: number, goals: { [string]: any })
	local props = _active[inst]
	if not props then
		props = {}
		_active[inst] = props
	end
	for prop, target in pairs(goals) do
		local existing = props[prop]
		local cur = (inst :: any)[prop]
		if existing then
			existing.Target = target
			existing.Damping = damping
			existing.Freq = frequency
		else
			local zeroVel: any = if typeof(target) == "UDim2"
				then { 0, 0, 0, 0 }
				elseif typeof(target) == "Color3" then { 0, 0, 0 }
				else 0
			props[prop] = {
				Target = target,
				Pos = cur,
				Vel = zeroVel,
				Damping = damping,
				Freq = frequency,
			}
		end
	end
	ensureLoop()
end

function Spring.Impulse(inst: Instance, prop: string, velocity: number, damping: number?, frequency: number?)
	local props = _active[inst]
	if not props then
		props = {}
		_active[inst] = props
	end
	local cur = (inst :: any)[prop]
	local existing = props[prop]
	if existing and type(existing.Vel) == "number" then
		existing.Vel += velocity
	else
		props[prop] = {
			Target = cur,
			Pos = cur,
			Vel = velocity,
			Damping = damping or 0.52,
			Freq = frequency or 12,
		}
	end
	ensureLoop()
end

function Spring.Stop(inst: Instance)
	_active[inst] = nil
	_missed[inst] = nil
	if next(_active) == nil and _conn then
		_conn:Disconnect()
		_conn = nil
	end
end

function Spring.StopAll()
	table.clear(_active)
	table.clear(_missed)
	if _conn then
		_conn:Disconnect()
		_conn = nil
	end
end

return Spring
