--!strict
--[[
	RUN FROM MONSTERS UI — Controllers/InputController.luau
	Remappable keybinds + real-time Multi-Device Input Mode detection
	(KeyboardMouse, Touch, Gamepad) with automatic glyph/badge swapping.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Core = script.Parent.Parent:WaitForChild("Core")
local UIStore = require(Core:WaitForChild("UIStore"))

export type InputMode = "KeyboardMouse" | "Touch" | "Gamepad"

local InputController = {}

local DEFAULTS: { [string]: string } = {
	BREATH = "MouseButton1",
	MODE   = "R",
	CLAW   = "Two",
	TAIL   = "Three",
	STOMP  = "Four",
	ROAR   = "Five",
	POSE   = "Six",
	PUNCH  = "MouseButton1",
	DASH   = "LeftShift",
	SLIDE  = "C",
}

local GAMEPAD_GLYPHS: { [string]: string } = {
	BREATH = "[R2]",
	MODE   = "[Y]",
	CLAW   = "[X]",
	TAIL   = "[B]",
	STOMP  = "[LB]",
	ROAR   = "[RB]",
	POSE   = "[D-UP]",
	PUNCH  = "[R2]",
	DASH   = "[L2]",
	SLIDE  = "[B]",
	SPEC_PREV = "[LB]",
	SPEC_NEXT = "[RB]",
}

local TOUCH_LABELS: { [string]: string } = {
	BREATH = "BEAM",
	MODE   = "MODE",
	CLAW   = "CLAW",
	TAIL   = "TAIL",
	STOMP  = "STOMP",
	ROAR   = "ROAR",
	POSE   = "POSE",
	PUNCH  = "PUNCH",
	DASH   = "DASH",
	SLIDE  = "SLIDE",
	SPEC_PREV = "PREV",
	SPEC_NEXT = "NEXT",
}

local GROUP: { [string]: string } = {
	BREATH = "MONSTER", MODE = "MONSTER", CLAW = "MONSTER", TAIL = "MONSTER",
	STOMP = "MONSTER", ROAR = "MONSTER", POSE = "MONSTER",
	PUNCH = "RUNNER", DASH = "RUNNER", SLIDE = "RUNNER",
}

local RESERVED: { [string]: boolean } = { W = true, A = true, S = true, D = true, Escape = true, Space = true, Tab = true }
local SHORT_LABELS: { [string]: string } = {
	MouseButton1 = "LMB", MouseButton2 = "RMB",
	LeftShift = "SHIFT", RightShift = "R-SHIFT",
	LeftControl = "CTRL", RightControl = "R-CTRL",
	Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
	Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
}

local _modeConn: RBXScriptConnection? = nil

local function classifyInputType(t: Enum.UserInputType?): InputMode?
	if not t then return nil end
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
	return nil
end

function InputController.GetInputMode(): InputMode
	local m = UIStore.Get("InputMode")
	if m == "Touch" or m == "Gamepad" or m == "KeyboardMouse" then
		return m
	end
	return "KeyboardMouse"
end

function InputController.StartModeTracking()
	if _modeConn then return end
	local initial: InputMode = "KeyboardMouse"
	local detected: InputMode? = nil
	pcall(function()
		detected = classifyInputType(UserInputService:GetLastInputType())
	end)
	if detected then
		initial = detected
	elseif UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		initial = "Touch"
	elseif UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled then
		initial = "Gamepad"
	end
	UIStore.Set("InputMode", initial)
	pcall(function()
		_modeConn = UserInputService.LastInputTypeChanged:Connect(function(t: Enum.UserInputType)
			local nextMode = classifyInputType(t)
			if nextMode and nextMode ~= UIStore.Get("InputMode") then
				UIStore.Set("InputMode", nextMode)
			end
		end)
	end)
end

function InputController.StopModeTracking()
	if _modeConn then
		_modeConn:Disconnect()
		_modeConn = nil
	end
end

function InputController.Get(action: string): string
	local map = UIStore.Get("InputBindings")
	if type(map) == "table" and type(map[action]) == "string" then
		return map[action]
	end
	return DEFAULTS[action] or ""
end

function InputController.Label(action: string): string
	local mode = InputController.GetInputMode()
	if mode == "Gamepad" then
		return GAMEPAD_GLYPHS[action] or "[X]"
	elseif mode == "Touch" then
		return TOUCH_LABELS[action] or action
	end
	local key = InputController.Get(action)
	local short = SHORT_LABELS[key] or string.upper(key)
	return "[" .. short .. "]"
end

function InputController.RawLabel(action: string): string
	local key = InputController.Get(action)
	return SHORT_LABELS[key] or string.upper(key)
end

function InputController.FromInput(input: InputObject): string?
	if input.UserInputType == Enum.UserInputType.MouseButton1 then return "MouseButton1" end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then return "MouseButton2" end
	if input.UserInputType == Enum.UserInputType.Keyboard then return input.KeyCode.Name end
	if input.UserInputType == Enum.UserInputType.Gamepad1 then return input.KeyCode.Name end
	return nil
end

function InputController.Matches(input: InputObject, action: string): boolean
	if input.UserInputType == Enum.UserInputType.Gamepad1 then
		local kc = input.KeyCode
		if action == "DASH" and kc == Enum.KeyCode.ButtonL2 then return true end
		if (action == "PUNCH" or action == "BREATH") and kc == Enum.KeyCode.ButtonR2 then return true end
		if (action == "SLIDE" or action == "TAIL") and kc == Enum.KeyCode.ButtonB then return true end
		if action == "CLAW" and kc == Enum.KeyCode.ButtonX then return true end
		if action == "MODE" and kc == Enum.KeyCode.ButtonY then return true end
		if action == "STOMP" and kc == Enum.KeyCode.ButtonL1 then return true end
		if action == "ROAR" and kc == Enum.KeyCode.ButtonR1 then return true end
		if action == "POSE" and kc == Enum.KeyCode.DPadUp then return true end
	end
	return InputController.FromInput(input) == InputController.Get(action)
end

function InputController.Set(action: string, key: string): (boolean, string)
	if not DEFAULTS[action] then return false, "Unknown action." end
	if RESERVED[key] then return false, "Movement & system keys are reserved." end
	for other in pairs(DEFAULTS) do
		if other ~= action and GROUP[other] == GROUP[action] and InputController.Get(other) == key then
			return false, "Already bound to " .. other .. "."
		end
	end
	local copy = table.clone(UIStore.Get("InputBindings") or DEFAULTS)
	copy[action] = key
	UIStore.Set("InputBindings", copy)
	local p = Players.LocalPlayer
	if p then p:SetAttribute("Keybind_" .. action, key) end
	return true, action .. " -> " .. InputController.RawLabel(action)
end

function InputController.Reset()
	UIStore.Set("InputBindings", table.clone(DEFAULTS))
	local p = Players.LocalPlayer
	if p then
		for k, v in pairs(DEFAULTS) do p:SetAttribute("Keybind_" .. k, v) end
	end
end

function InputController.Restore()
	local p = Players.LocalPlayer
	if not p then return end
	local map = table.clone(DEFAULTS)
	-- Deterministic action order so conflict repair is stable across sessions:
	-- the first action (alphabetically) within a group keeps a contested key.
	local actions = {}
	for action in pairs(DEFAULTS) do table.insert(actions, action) end
	table.sort(actions)
	local used: { [string]: boolean } = {}
	for _, action in ipairs(actions) do
		local saved = p:GetAttribute("Keybind_" .. action)
		if type(saved) == "string" and not RESERVED[saved] then
			local claim = (GROUP[action] or "?") .. "\0" .. saved
			if not used[claim] then
				used[claim] = true
				map[action] = saved
			end
			-- Conflicting saved bindings stay at default instead of shadowing.
		end
	end
	UIStore.Set("InputBindings", map)
end

return InputController
