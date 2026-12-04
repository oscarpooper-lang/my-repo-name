--!strict
--[[
	RUN FROM MONSTERS UI — Core/UIAnimator.luau
	Lone source of truth for zero-fighting TweenService playback, shared 30 Hz step clock,
	count-up tickers, screen shake (Settings-aware), and clean teardown.
]]

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

-- Optional UIStore lookup (stays safe in standalone unit test environments)
local UIStore: any = nil
pcall(function()
	if script and script.Parent then
		local storeMod = script.Parent:FindFirstChild("UIStore")
		if storeMod then
			UIStore = require(storeMod :: any)
		end
	end
end)

export type StepSubscription = {
	Disconnect: (self: StepSubscription) -> (),
}

local UIAnimator = {}

local _active: { [Instance]: { [string]: Tween } } = setmetatable({}, { __mode = "k" }) :: any
local _stepCallbacks: { [any]: (number) -> () } = {}
local _stepConn: RBXScriptConnection? = nil
local _countSteps: { [TextLabel]: StepSubscription } = setmetatable({}, { __mode = "k" }) :: any
local _shakeSteps: { [GuiObject]: { Connection: StepSubscription, Original: UDim2 } } = setmetatable({}, { __mode = "k" }) :: any
local _fadeTargets: { [Instance]: { [string]: number } } = setmetatable({}, { __mode = "k" }) :: any
local _destroyed = false

local function getScale(gui: GuiObject): UIScale
	local existing = gui:FindFirstChildOfClass("UIScale")
	if existing then
		return existing
	end
	local created = Instance.new("UIScale")
	created.Parent = gui
	return created
end

--// ZERO-FIGHTING TWEEN PLAYBACK --------------------------------------------
function UIAnimator.Play(inst: Instance, info: TweenInfo, goals: { [string]: any }, group: string?): Tween
	local key = group or "default"
	local map = _active[inst]
	if not map then
		map = {}
		_active[inst] = map
	end
	if map[key] then
		pcall(function() map[key]:Cancel() end)
	end
	local tw = TweenService:Create(inst, info, goals)
	map[key] = tw
	local completed = tw.Completed
	if completed then
		if typeof((completed :: any).Once) == "function" then
			completed:Once(function()
				if map[key] == tw then
					map[key] = nil
				end
			end)
		else
			completed:Connect(function()
				if map[key] == tw then
					map[key] = nil
				end
			end)
		end
	end
	tw:Play()
	return tw
end

--// SHARED 30 HZ STEP CLOCK -------------------------------------------------
function UIAnimator.RegisterStep(callback: (number) -> ()): StepSubscription
	local token = {}
	_stepCallbacks[token] = callback
	if not _stepConn then
		local accumulated = 0
		_stepConn = RunService.Heartbeat:Connect(function(dt: number)
			if _destroyed then return end
			accumulated += dt
			if accumulated < 1 / 30 then return end
			local elapsed = accumulated
			accumulated = 0
			for _, fn in pairs(_stepCallbacks) do
				local ok, err = pcall(fn :: any, elapsed)
				if not ok then
					warn("[Core/UIAnimator] step error: " .. tostring(err))
				end
			end
		end)
	end
	local sub: StepSubscription = {
		Disconnect = function(_self: StepSubscription)
			_stepCallbacks[token] = nil
			if next(_stepCallbacks) == nil and _stepConn then
				_stepConn:Disconnect()
				_stepConn = nil
			end
		end,
	}
	return sub
end

--// COUNT-UP TICKER ---------------------------------------------------------
function UIAnimator.CountUp(label: TextLabel, from: number, to: number, duration: number?, formatter: ((number) -> string)?, ease: ((number) -> number)?)
	if _countSteps[label] then
		_countSteps[label]:Disconnect()
	end
	local span = math.max(duration or 0.5, 0.001)
	local formatValue = formatter or function(n: number)
		return tostring(math.floor(n))
	end
	local easeOut = ease or function(t: number)
		return 1 - (1 - t) * (1 - t)
	end
	local elapsed = 0
	local conn: StepSubscription
	conn = UIAnimator.RegisterStep(function(dt: number)
		if not label.Parent then
			conn:Disconnect()
			_countSteps[label] = nil
			return
		end
		elapsed += dt
		local t = math.clamp(elapsed / span, 0, 1)
		label.Text = formatValue(from + (to - from) * easeOut(t))
		if t >= 1 then
			label.Text = formatValue(to)
			conn:Disconnect()
			_countSteps[label] = nil
		end
	end)
	_countSteps[label] = conn
end

--// SETTINGS-AWARE SCREEN SHAKE ---------------------------------------------
function UIAnimator.Shake(target: GuiObject, intensity: number?, duration: number?)
	local mode = "LOW"
	if UIStore and type(UIStore.Get) == "function" then
		local settings = UIStore.Get("Settings")
		if type(settings) == "table" and type(settings.ScreenShake) == "string" then
			mode = settings.ScreenShake
		end
	end
	if mode == "OFF" then
		return
	end
	local scale = if mode == "HIGH" then 1.4 elseif mode == "MED" then 1.0 else 0.65
	local existing = _shakeSteps[target]
	if existing then
		existing.Connection:Disconnect()
		target.Position = existing.Original
	end
	local strength = (intensity or 6) * scale
	local span = math.max(duration or 0.22, 0.001)
	local original = target.Position
	local elapsed = 0
	local conn: StepSubscription
	conn = UIAnimator.RegisterStep(function(dt: number)
		if not target.Parent then
			conn:Disconnect()
			_shakeSteps[target] = nil
			return
		end
		elapsed += dt
		local t = math.clamp(elapsed / span, 0, 1)
		if t >= 1 then
			target.Position = original
			conn:Disconnect()
			_shakeSteps[target] = nil
			return
		end
		local decay = 1 - t
		target.Position = UDim2.new(
			original.X.Scale,
			original.X.Offset + (math.random() * 2 - 1) * strength * decay,
			original.Y.Scale,
			original.Y.Offset + (math.random() * 2 - 1) * strength * decay
		)
	end)
	_shakeSteps[target] = { Connection = conn, Original = original }
end

--// PRESET HELPERS (Legacy-compatible) --------------------------------------
local function fadeProperties(object: Instance): { [string]: number }
	local props: { [string]: number } = {}
	if object:IsA("GuiObject") then props.BackgroundTransparency = object.BackgroundTransparency end
	if object:IsA("TextLabel") or object:IsA("TextButton") or object:IsA("TextBox") then
		props.TextTransparency = object.TextTransparency
		props.TextStrokeTransparency = object.TextStrokeTransparency
	elseif object:IsA("ImageLabel") or object:IsA("ImageButton") or object:IsA("ViewportFrame") then
		props.ImageTransparency = object.ImageTransparency
	end
	if object:IsA("UIStroke") then props.Transparency = object.Transparency end
	return props
end

function UIAnimator.FadeOut(gui: GuiObject, duration: number?)
	local all = gui:GetDescendants()
	table.insert(all, gui)
	for _, object in ipairs(all) do
		local props = fadeProperties(object)
		if next(props) then
			if not _fadeTargets[object] then _fadeTargets[object] = props end
			local goal = {}
			for key in pairs(props) do goal[key] = 1 end
			UIAnimator.Play(object, TweenInfo.new(duration or 0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), goal, "fade")
		end
	end
end

function UIAnimator.FadeIn(gui: GuiObject, duration: number?)
	gui.Visible = true
	local all = gui:GetDescendants()
	table.insert(all, gui)
	for _, object in ipairs(all) do
		local goal = _fadeTargets[object]
		if goal then
			_fadeTargets[object] = nil
			UIAnimator.Play(object, TweenInfo.new(duration or 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal, "fade")
		end
	end
end

function UIAnimator.ScaleIn(gui: GuiObject, fromScale: number?, duration: number?)
	local scale = getScale(gui)
	scale.Scale = fromScale or 0.94
	UIAnimator.Play(scale, TweenInfo.new(duration or 0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Scale = 1 }, "scale")
end

function UIAnimator.ScaleOut(gui: GuiObject, duration: number?)
	local scale = getScale(gui)
	UIAnimator.Play(scale, TweenInfo.new(duration or 0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0.96 }, "scale")
end

function UIAnimator.Pulse(gui: GuiObject, peakScale: number?, duration: number?)
	local scale = getScale(gui)
	local half = (duration or 0.2) / 2
	local up = UIAnimator.Play(scale, TweenInfo.new(half, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = peakScale or 1.06 }, "pulse")
	-- Once (not Connect): the rebound listener must not outlive the tween.
	up.Completed:Once(function(state)
		if state ~= Enum.PlaybackState.Completed or _destroyed or not scale.Parent then return end
		UIAnimator.Play(scale, TweenInfo.new(half, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 }, "pulse")
	end)
end

function UIAnimator.ModalEnter(panel: GuiObject)
	UIAnimator.ScaleIn(panel, 0.94, 0.24)
	UIAnimator.FadeIn(panel, 0.20)
end

function UIAnimator.ModalExit(panel: GuiObject, onDone: (() -> ())?)
	UIAnimator.ScaleOut(panel, 0.16)
	UIAnimator.FadeOut(panel, 0.16)
	if onDone then
		task.delay(0.18, onDone)
	end
end

function UIAnimator.MeterFill(bar: Frame, fraction: number, duration: number?)
	UIAnimator.Play(bar, TweenInfo.new(duration or 0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1),
	}, "meter")
end

function UIAnimator.CancelAll()
	for _, map in pairs(_active) do
		for _, tw in pairs(map) do
			pcall(function() tw:Cancel() end)
		end
	end
	table.clear(_active)
end

function UIAnimator.Destroy()
	_destroyed = true
	table.clear(_stepCallbacks)
	if _stepConn then
		_stepConn:Disconnect()
		_stepConn = nil
	end
	UIAnimator.CancelAll()
	table.clear(_countSteps)
	table.clear(_shakeSteps)
end

return UIAnimator
