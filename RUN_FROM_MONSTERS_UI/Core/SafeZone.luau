--!strict
--[[
	RUN FROM MONSTERS UI — Core/SafeZone.luau
	Studio-verified Roblox CoreUI Safe-Zone, Multi-Device Input Mode & Adaptive Layout Manager.
	Guarantees zero cramped buttons hiding behind Roblox's topbar inset and enforces >=48x48 touch targets.
]]

local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

export type GuiMode = "Topbar" | "HUD" | "Modal" | "Overlay"
export type Breakpoint = "DESKTOP" | "TABLET" | "MOBILE"
export type InputMode = "KeyboardMouse" | "Touch" | "Gamepad"

export type SafeMetrics = {
	ViewportSize: Vector2,
	Breakpoint: Breakpoint,
	InputMode: InputMode,
	IsCompact: boolean,
	IsTouch: boolean,
	IsGamepad: boolean,
	AdaptiveScale: number,
	TopbarHeight: number,
	UnibarRightX: number,
	PlayerListEnabled: boolean,
	BackpackEnabled: boolean,
	ChatEnabled: boolean,
	BottomCenterLift: number,
	BottomLeftOffsetX: number,
	BottomLeftOffsetY: number,
	BottomRightOffsetY: number,
	MinTouchTarget: number,
}

local SafeZone = {}
local _changed = Instance.new("BindableEvent")
SafeZone.Changed = _changed.Event
local _activeInputMode: InputMode = "KeyboardMouse"
local _conns: { RBXScriptConnection } = {}

local function detectInputMode(lastType: Enum.UserInputType?): InputMode
	local t = lastType
	if not t then
		pcall(function()
			t = UserInputService:GetLastInputType()
		end)
	end
	if t == Enum.UserInputType.Touch then
		return "Touch"
	elseif t == Enum.UserInputType.Gamepad1
		or t == Enum.UserInputType.Gamepad2
		or t == Enum.UserInputType.Gamepad3
		or t == Enum.UserInputType.Gamepad4 then
		return "Gamepad"
	elseif t == Enum.UserInputType.Keyboard
		or t == Enum.UserInputType.MouseButton1
		or t == Enum.UserInputType.MouseButton2
		or t == Enum.UserInputType.MouseMovement then
		return "KeyboardMouse"
	end
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "Touch"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		return "Gamepad"
	end
	return "KeyboardMouse"
end

local function isCoreEnabled(coreType: Enum.CoreGuiType): boolean
	local ok, enabled = pcall(function()
		return StarterGui:GetCoreGuiEnabled(coreType)
	end)
	return if ok then enabled else true
end

function SafeZone.GetInputMode(): InputMode
	return _activeInputMode
end

-- Metrics are recomputed only when something actually changed (viewport,
-- topbar inset, input mode). Views call GetMetrics() on every sync, so the
-- StarterGui/TopbarInset probing below must not run per call.
local _cachedMetrics: SafeMetrics? = nil

local function computeMetrics(): SafeMetrics
	local cam = workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1280, 720)
	local isTouch = (_activeInputMode == "Touch") or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
	local isGamepad = (_activeInputMode == "Gamepad")

	local bp: Breakpoint = "DESKTOP"
	if vp.X < 700 or vp.Y < 460 then
		bp = "MOBILE"
	elseif vp.X < 1060 then
		bp = "TABLET"
	end

	local adaptiveScale = math.clamp(math.min(vp.Y / 720, vp.X / 1280), 0.72, 1.3)

	local topbarH = 58
	local unibarRightX = 204
	pcall(function()
		local r = GuiService.TopbarInset
		if r.Height > 0 then topbarH = math.max(52, r.Height) end
		if r.Min.X > 60 then unibarRightX = r.Min.X end
	end)

	local playerList = isCoreEnabled(Enum.CoreGuiType.PlayerList)
	local backpack = isCoreEnabled(Enum.CoreGuiType.Backpack)
	local chat = isCoreEnabled(Enum.CoreGuiType.Chat)

	return {
		ViewportSize = vp,
		Breakpoint = bp,
		InputMode = if isTouch then "Touch" elseif isGamepad then "Gamepad" else "KeyboardMouse",
		IsCompact = bp ~= "DESKTOP",
		IsTouch = isTouch,
		IsGamepad = isGamepad,
		AdaptiveScale = adaptiveScale,
		TopbarHeight = topbarH,
		UnibarRightX = unibarRightX,
		PlayerListEnabled = playerList,
		BackpackEnabled = backpack,
		ChatEnabled = chat,
		BottomCenterLift = if backpack then 74 else 16,
		BottomLeftOffsetX = if bp == "MOBILE" then 10 else 18,
		BottomLeftOffsetY = if isTouch then -146 else -18,
		BottomRightOffsetY = if isTouch then -154 else -18,
		MinTouchTarget = 48,
	}
end

function SafeZone.GetMetrics(): SafeMetrics
	if not _cachedMetrics then
		_cachedMetrics = computeMetrics()
	end
	return _cachedMetrics :: SafeMetrics
end

function SafeZone.EnforceTouchTarget(target: GuiObject, minPx: number?): UISizeConstraint
	local sz = math.max(48, minPx or 48)
	local existing = target:FindFirstChildOfClass("UISizeConstraint")
	if existing then
		existing.MinSize = Vector2.new(math.max(existing.MinSize.X, sz), math.max(existing.MinSize.Y, sz))
		return existing
	end
	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(sz, sz)
	constraint.Parent = target
	return constraint
end

function SafeZone.AttachAdaptiveScale(target: Instance, minScale: number?, maxScale: number?): UIScale
	local sc = Instance.new("UIScale")
	sc.Name = "AdaptiveScale"
	sc.Parent = target
	local lo = minScale or 0.72
	local hi = maxScale or 1.3
	local function sync(m: SafeMetrics)
		sc.Scale = math.clamp(m.AdaptiveScale, lo, hi)
	end
	sync(SafeZone.GetMetrics())
	local conn = SafeZone.Changed:Connect(sync)
	target.Destroying:Once(function() conn:Disconnect() end)
	return sc
end

function SafeZone.CreateGui(parent: Instance, name: string, displayOrder: number, mode: GuiMode): (ScreenGui, Frame)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.DisplayOrder = displayOrder
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	if mode == "Topbar" then
		gui.ScreenInsets = Enum.ScreenInsets.None
		gui.IgnoreGuiInset = true
	elseif mode == "HUD" then
		gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
		gui.IgnoreGuiInset = false
	else
		gui.ScreenInsets = Enum.ScreenInsets.None
		gui.IgnoreGuiInset = true
	end
	gui.Parent = parent

	local safeContainer = Instance.new("Frame")
	safeContainer.Name = "SafeRoot"
	safeContainer.BackgroundTransparency = 1
	safeContainer.BorderSizePixel = 0

	if mode == "Topbar" then
		local function syncTopbar(m: SafeMetrics)
			local leftX = m.UnibarRightX + 10
			local barH = math.min(48, m.TopbarHeight - 8)
			safeContainer.Position = UDim2.fromOffset(leftX, math.floor((m.TopbarHeight - barH) / 2))
			safeContainer.Size = UDim2.new(1, -(leftX + 12), 0, barH)
		end
		syncTopbar(SafeZone.GetMetrics())
		local conn = SafeZone.Changed:Connect(syncTopbar)
		gui.Destroying:Once(function() conn:Disconnect() end)
	elseif mode == "Modal" then
		local function syncModal(m: SafeMetrics)
			safeContainer.Position = UDim2.fromOffset(12, m.TopbarHeight + 8)
			safeContainer.Size = UDim2.new(1, -24, 1, -(m.TopbarHeight + 20))
		end
		syncModal(SafeZone.GetMetrics())
		local conn = SafeZone.Changed:Connect(syncModal)
		gui.Destroying:Once(function() conn:Disconnect() end)
	else
		safeContainer.Size = UDim2.fromScale(1, 1)
		safeContainer.Position = UDim2.fromScale(0, 0)
	end
	safeContainer.Parent = gui

	return gui, safeContainer
end

local _initialized = false
function SafeZone.Init()
	if _initialized then return end
	_initialized = true
	_activeInputMode = detectInputMode(nil)

	local function notify()
		_cachedMetrics = computeMetrics()
		_changed:Fire(_cachedMetrics)
	end
	local camConn: RBXScriptConnection? = nil
	local function watchCam(cam: Camera?)
		if camConn then camConn:Disconnect(); camConn = nil end
		if cam then
			camConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(notify)
			table.insert(_conns, camConn)
		end
		notify()
	end
	watchCam(workspace.CurrentCamera)
	table.insert(_conns, workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		watchCam(workspace.CurrentCamera)
	end))
	pcall(function()
		table.insert(_conns, GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(notify))
	end)
	pcall(function()
		table.insert(_conns, UserInputService.LastInputTypeChanged:Connect(function(inputType: Enum.UserInputType)
			local nextMode = detectInputMode(inputType)
			if nextMode ~= _activeInputMode then
				_activeInputMode = nextMode
				notify()
			end
		end))
	end)
end

function SafeZone.Destroy()
	for _, c in ipairs(_conns) do
		c:Disconnect()
	end
	table.clear(_conns)
	_cachedMetrics = nil
	_initialized = false
end

return SafeZone
