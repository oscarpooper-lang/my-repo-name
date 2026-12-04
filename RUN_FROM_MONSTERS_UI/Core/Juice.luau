--!strict
--[[
	RUN FROM MONSTERS UI — Core/Juice.luau
	Spring-first kinetic juice primitives:
	  - Juice.AttachSpringButton -> 2px hover lift (damping=0.72, freq=18), 0.94 press compression + micro-tick
	  - Juice.RollNumber         -> Smooth odometer counter roll + elastic scale punch
	  - Juice.Burst              -> 2D UI confetti / spark / coin particle explosion with gravity
	  - Juice.Ripple             -> Expanding neon impact shockwave ring on clicks & abilities
	  - Juice.ReadySlam          -> Unmistakable audio-visual READY slam when abilities unlock
	  - Juice.Shimmer            -> Diagonal glossy light-glint sweep on rare cards & CTAs
	  - Juice.CascadeIn          -> Staggered 35ms elastic pop-in for modal grids & hotbars
]]

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Spring = require(script.Parent:WaitForChild("Spring"))
local UISounds = require(script.Parent:WaitForChild("UISounds"))

local Juice = {}

--// 1. SPRING-FIRST INTERACTIVE BUTTON LANGUAGE -----------------------------
function Juice.AttachSpringButton(
	button: GuiButton,
	visualTarget: GuiObject?,
	opts: { HoverLiftPx: number?, PressScale: number?, HoverSound: boolean?, ClickSound: boolean? }?
): () -> ()
	local target: GuiObject = visualTarget or button
	local liftPx = if opts and opts.HoverLiftPx ~= nil then opts.HoverLiftPx else 2
	local pressScale = if opts and opts.PressScale ~= nil then opts.PressScale else 0.94
	local playHover = if opts and opts.HoverSound ~= nil then opts.HoverSound else true
	local playClick = if opts and opts.ClickSound ~= nil then opts.ClickSound else true

	local sc = target:FindFirstChildOfClass("UIScale")
	if not sc then
		sc = Instance.new("UIScale")
		sc.Scale = 1
		sc.Parent = target
	end

	local basePos = target.Position
	local hovered = false
	local pressed = false

	local function sync()
		if not target.Parent then return end
		local yOffset = if pressed then 1 elseif hovered then -liftPx else 0
		local targetScale = if pressed then pressScale elseif hovered then 1.03 else 1.0
		local preset = if pressed then Spring.Presets.Press else Spring.Presets.Hover
		Spring.Target(sc :: UIScale, preset.Damping, preset.Frequency, { Scale = targetScale })
		if liftPx ~= 0 then
			Spring.Target(target, preset.Damping, preset.Frequency, {
				Position = UDim2.new(basePos.X.Scale, basePos.X.Offset, basePos.Y.Scale, basePos.Y.Offset + yOffset),
			})
		end
	end

	local conns: { RBXScriptConnection } = {}
	table.insert(conns, button.MouseEnter:Connect(function()
		hovered = true
		if playHover then UISounds.Play("Hover") end
		sync()
	end))
	table.insert(conns, button.MouseLeave:Connect(function()
		hovered = false
		pressed = false
		sync()
	end))
	table.insert(conns, button.MouseButton1Down:Connect(function()
		pressed = true
		if playClick then UISounds.Play("Click") end
		sync()
	end))
	table.insert(conns, button.MouseButton1Up:Connect(function()
		pressed = false
		sync()
	end))

	return function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		table.clear(conns)
		Spring.Stop(target)
		if sc then Spring.Stop(sc) end
	end
end

--// 2. ROLLING ODOMETER COUNTER ---------------------------------------------
local _rollTokens: { [TextLabel]: number } = setmetatable({}, { __mode = "k" }) :: any

function Juice.RollNumber(label: TextLabel, fromVal: number, toVal: number, duration: number?, formatter: ((number) -> string)?)
	local token = (_rollTokens[label] or 0) + 1
	_rollTokens[label] = token
	local dur = duration or 0.32
	local fmt = formatter or function(n: number) return tostring(math.floor(n + 0.5)) end

	local sc = label:FindFirstChildOfClass("UIScale")
	if sc then
		Spring.Impulse(sc, "Scale", 2.2, 0.52, 12)
	end

	task.spawn(function()
		local elapsed = 0
		while elapsed < dur and label.Parent and _rollTokens[label] == token do
			elapsed += task.wait()
			local alpha = math.clamp(elapsed / dur, 0, 1)
			local eased = 1 - math.pow(1 - alpha, 3)
			label.Text = fmt(fromVal + (toVal - fromVal) * eased)
		end
		if label.Parent and _rollTokens[label] == token then
			label.Text = fmt(toVal)
		end
	end)
end

--// 3. 2D UI SPARK / CONFETTI BURST -----------------------------------------
function Juice.Burst(parent: Instance, origin: UDim2, colors: { Color3 }, count: number?)
	local n = math.clamp(count or 10, 4, 18)
	local rng = Random.new()
	for i = 1, n do
		local angle = (i / n) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local speed = rng:NextNumber(95, 220)
		local vx = math.cos(angle) * speed
		local vy = math.sin(angle) * speed - rng:NextNumber(50, 120)
		local sz = rng:NextInteger(6, 11)
		local col = colors[((i - 1) % #colors) + 1]

		local p = Instance.new("Frame")
		p.Name = "JuiceSpark"
		p.Size = UDim2.fromOffset(sz, sz)
		p.AnchorPoint = Vector2.new(0.5, 0.5)
		p.Position = origin
		p.BackgroundColor3 = col
		p.BorderSizePixel = 0
		p.Rotation = rng:NextNumber(0, 360)
		p.ZIndex = 95
		p.Parent = parent

		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0, if i % 2 == 0 then 99 else 3)
		c.Parent = p

		local st = Instance.new("UIStroke")
		st.Color = Color3.fromHex("#090C15")
		st.Thickness = 1.5
		st.Parent = p

		local spin = rng:NextNumber(-360, 360)
		local life = rng:NextNumber(0.38, 0.62)
		local px, py = origin.X.Offset, origin.Y.Offset
		local sx, sy = origin.X.Scale, origin.Y.Scale
		local t = 0
		local conn: RBXScriptConnection
		conn = RunService.RenderStepped:Connect(function(dt: number)
			t += dt
			if t >= life or not p.Parent then
				conn:Disconnect()
				if p.Parent then p:Destroy() end
				return
			end
			vy += 520 * dt
			px += vx * dt
			py += vy * dt
			p.Position = UDim2.new(sx, px, sy, py)
			p.Rotation += spin * dt
			local a = t / life
			p.BackgroundTransparency = a * a
			st.Transparency = a * a
		end)
	end
end

--// 4. CLICK / ABILITY NEON RIPPLE RING -------------------------------------
function Juice.Ripple(target: GuiObject, color: Color3?)
	local ring = Instance.new("Frame")
	ring.Name = "JuiceRipple"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = UDim2.fromScale(0.3, 0.3)
	ring.BackgroundTransparency = 1
	ring.ZIndex = target.ZIndex + 6
	ring.Parent = target

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = ring

	local stroke = Instance.new("UIStroke")
	stroke.Color = color or Color3.new(1, 1, 1)
	stroke.Thickness = 3
	stroke.Transparency = 0.1
	stroke.Parent = ring

	local tw1 = TweenService:Create(ring, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(1.38, 1.38),
	})
	local tw2 = TweenService:Create(stroke, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
		Thickness = 1,
	})
	tw1:Play()
	tw2:Play()
	tw1.Completed:Once(function()
		if ring.Parent then ring:Destroy() end
	end)
end

--// 5. UNMISTAKABLE ABILITY "READY" SLAM ------------------------------------
function Juice.ReadySlam(target: GuiObject, accent: Color3, labelText: string?)
	UISounds.Play("ReadySlam", 1.05)
	Juice.Ripple(target, accent)

	local sc = target:FindFirstChildOfClass("UIScale")
	if not sc then
		sc = Instance.new("UIScale")
		sc.Scale = 1
		sc.Parent = target
	end
	(sc :: UIScale).Scale = 1.24
	Spring.Target(sc :: UIScale, Spring.Presets.Slam.Damping, Spring.Presets.Slam.Frequency, { Scale = 1 })

	local flash = Instance.new("Frame")
	flash.Name = "ReadyFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = accent
	flash.BackgroundTransparency = 0.25
	flash.BorderSizePixel = 0
	flash.ZIndex = target.ZIndex + 10
	flash.Parent = target

	local existingCorner = target:FindFirstChildOfClass("UICorner")
	if existingCorner then existingCorner:Clone().Parent = flash end

	local badge = Instance.new("TextLabel")
	badge.Name = "ReadyBadge"
	badge.Size = UDim2.fromScale(1, 0.36)
	badge.Position = UDim2.fromScale(0, 0.32)
	badge.BackgroundTransparency = 1
	badge.Font = Enum.Font.GothamBlack
	badge.Text = labelText or "READY"
	badge.TextSize = 12
	badge.TextColor3 = Color3.new(1, 1, 1)
	badge.TextStrokeColor3 = Color3.fromHex("#090C15")
	badge.TextStrokeTransparency = 0
	badge.ZIndex = target.ZIndex + 11
	badge.Parent = flash

	local tw = TweenService:Create(flash, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 1,
	})
	local twText = TweenService:Create(badge, TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	tw:Play()
	twText:Play()
	tw.Completed:Once(function()
		if flash.Parent then flash:Destroy() end
	end)
end

--// 6. DIAGONAL GLOSSY SHIMMER SWEEP ----------------------------------------
function Juice.Shimmer(frame: GuiObject, interval: number?)
	local overlay = Instance.new("Frame")
	overlay.Name = "ShimmerSweep"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(1, 1, 1)
	overlay.BackgroundTransparency = 0
	overlay.BorderSizePixel = 0
	overlay.ZIndex = frame.ZIndex + 3
	overlay.Parent = frame

	local existingCorner = frame:FindFirstChildOfClass("UICorner")
	if existingCorner then
		existingCorner:Clone().Parent = overlay
	end

	local grad = Instance.new("UIGradient")
	grad.Rotation = 25
	grad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.38, 1),
		NumberSequenceKeypoint.new(0.5, 0.62),
		NumberSequenceKeypoint.new(0.62, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	grad.Offset = Vector2.new(-1.2, 0)
	grad.Parent = overlay

	local waitSec = interval or 3.2
	task.spawn(function()
		while overlay.Parent do
			grad.Offset = Vector2.new(-1.2, 0)
			local tw = TweenService:Create(grad, TweenInfo.new(0.75, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
				Offset = Vector2.new(1.2, 0),
			})
			tw:Play()
			tw.Completed:Wait()
			task.wait(waitSec)
		end
	end)
end

--// 7. STAGGERED 35ms ELASTIC CASCADE ENTRANCE ------------------------------
function Juice.CascadeIn(frames: { GuiObject }, staggerSec: number?)
	local step = staggerSec or 0.035
	for i, f in ipairs(frames) do
		local sc = f:FindFirstChildOfClass("UIScale")
		if not sc then
			sc = Instance.new("UIScale")
			sc.Parent = f
		end
		(sc :: UIScale).Scale = 0.01
		task.delay((i - 1) * step, function()
			if f.Parent and sc and sc.Parent then
				Spring.Target(sc :: UIScale, Spring.Presets.Modal.Damping, Spring.Presets.Modal.Frequency, { Scale = 1 })
			end
		end)
	end
end

return Juice
