--!strict
--[[
	RUN FROM MONSTERS UI — Components/RadialMeter.luau
	Zero-asset radial progress arc / cooldown sweep built from dual clipped half-rings.
	Powers RunnerHUD's peripheral stamina arc (amber flash < 25%) and MonsterHUD's radial cooldown sweeps!
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local Trove = require(Core:WaitForChild("Trove"))

export type RadialMeterOptions = {
	Name: string?,
	Size: UDim2?,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Color: Color3?,
	TrackColor: Color3?,
	Thickness: number?,
	ZIndex: number?,
	Parent: Instance?,
}

export type RadialMeterHandle = {
	Root: Frame,
	SetProgress: (self: RadialMeterHandle, alpha01: number) -> (),
	SetColor: (self: RadialMeterHandle, color: Color3) -> (),
	Destroy: (self: RadialMeterHandle) -> (),
}

local RadialMeter = {}

function RadialMeter.New(opts: RadialMeterOptions): RadialMeterHandle
	local trove = Trove.New()
	local color = opts.Color or UITheme.Tokens.Runner.Accent
	local trackColor = opts.TrackColor or UITheme.Tokens.Surface.Track
	local thickness = opts.Thickness or 5
	local z = opts.ZIndex or 6

	local root = Instance.new("Frame")
	root.Name = opts.Name or "RadialMeter"
	root.Size = opts.Size or UDim2.fromOffset(64, 64)
	root.Position = opts.Position or UDim2.fromOffset(0, 0)
	root.AnchorPoint = opts.AnchorPoint or Vector2.new(0.5, 0.5)
	root.BackgroundTransparency = 1
	root.ZIndex = z
	root.Parent = opts.Parent
	trove:Add(root)

	-- Background track ring
	local track = Instance.new("Frame")
	track.Name = "TrackRing"
	track.Size = UDim2.fromScale(1, 1)
	track.BackgroundTransparency = 1
	track.ZIndex = z
	track.Parent = root
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(1, 0)
	tc.Parent = track
	local ts = Instance.new("UIStroke")
	ts.Color = trackColor
	ts.Thickness = thickness
	ts.Transparency = 0.35
	ts.Parent = track

	-- Helper to build right/left clipped half-circles
	local function makeHalf(name: string, xScale: number): (Frame, UIStroke)
		local clip = Instance.new("Frame")
		clip.Name = name .. "Clip"
		clip.Size = UDim2.fromScale(0.5, 1)
		clip.Position = UDim2.fromScale(xScale, 0)
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.ZIndex = z + 1
		clip.Parent = root

		local spinner = Instance.new("Frame")
		spinner.Name = name .. "Spinner"
		spinner.Size = UDim2.fromScale(2, 1)
		spinner.Position = UDim2.fromScale(if xScale == 0 then 0 else -1, 0)
		spinner.BackgroundTransparency = 1
		spinner.ZIndex = z + 1
		spinner.Parent = clip

		local ring = Instance.new("Frame")
		ring.Size = UDim2.fromScale(1, 1)
		ring.BackgroundTransparency = 1
		ring.ZIndex = z + 1
		ring.Parent = spinner
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(1, 0)
		rc.Parent = ring
		local rs = Instance.new("UIStroke")
		rs.Color = color
		rs.Thickness = thickness
		rs.Parent = ring

		return spinner, rs
	end

	local rightSpin, rightStroke = makeHalf("Right", 0.5)
	local leftSpin, leftStroke = makeHalf("Left", 0)

	-- Idempotency cache: cooldown sweeps re-fire SetProgress every tick.
	-- (-1 sentinel so the initial setProgress(1) below always applies.)
	local lastProgress = -1
	local lastColor = color

	local function setProgress(alpha01: number)
		local p = math.clamp(alpha01, 0, 1)
		if math.abs(p - lastProgress) < 0.0015 then
			return
		end
		lastProgress = p
		local deg = p * 360
		if deg <= 180 then
			rightSpin.Rotation = deg - 180
			leftSpin.Rotation = -180
			leftSpin.Visible = false
			rightSpin.Visible = deg > 0.5
		else
			rightSpin.Rotation = 0
			rightSpin.Visible = true
			leftSpin.Visible = true
			leftSpin.Rotation = (deg - 180) - 180
		end
	end

	setProgress(1)

	return {
		Root = root,
		SetProgress = function(_self, alpha01: number)
			setProgress(alpha01)
		end,
		SetColor = function(_self, col: Color3)
			if col == lastColor then
				return
			end
			lastColor = col
			color = col
			rightStroke.Color = col
			leftStroke.Color = col
		end,
		Destroy = function()
			trove:Destroy()
		end,
	}
end

return RadialMeter
