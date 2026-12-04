--!strict
-- Client-side UI input bindings. They express input intent only; the server
-- remains responsible for role, timing, action, cooldown and damage validation.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local root = ReplicatedStorage:WaitForChild("RUN_FROM_MONSTERS_UI")
local Network = require(root:WaitForChild("UINetwork"))
local Players = game:GetService("Players")

local Bindings = {}
local DEFAULTS: {[string]: string} = {
	CLAW = "MouseButton1", TAIL = "Q", BEAM = "E", POSE = "R",
	PUNCH = "MouseButton1", DASH = "LeftShift", SLIDE = "C",
}
local GROUP: {[string]: string} = {
	CLAW = "MONSTER", TAIL = "MONSTER", BEAM = "MONSTER", POSE = "MONSTER",
	PUNCH = "RUNNER", DASH = "RUNNER", SLIDE = "RUNNER",
}
local RESERVED: {[string]: boolean} = {W=true, A=true, S=true, D=true, Escape=true, Space=true, Tab=true}
local ALLOWED: {[string]: boolean} = {LeftShift=true, RightShift=true, LeftControl=true, RightControl=true, LeftAlt=true, RightAlt=true, MouseButton1=true, MouseButton2=true}
for code = string.byte("A"), string.byte("Z") do
	local key = string.char(code)
	if not RESERVED[key] then ALLOWED[key] = true end
end
for code = 0, 9 do
	local names = {"Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"}
	ALLOWED[names[code + 1]] = true
end

function Bindings.Get(action: string): string
	local current = Network.Get("InputBindings")
	if type(current) == "table" and type(current[action]) == "string" then return current[action] end
	return DEFAULTS[action] or ""
end

function Bindings.Label(action: string): string
	local name = Bindings.Get(action)
	local labels: {[string]: string} = {MouseButton1="M1", MouseButton2="M2", LeftShift="L-SHIFT", RightShift="R-SHIFT", LeftControl="L-CTRL", RightControl="R-CTRL", LeftAlt="L-ALT", RightAlt="R-ALT"}
	return labels[name] or string.upper(name)
end

function Bindings.FromInput(input: InputObject): string?
	if input.UserInputType == Enum.UserInputType.MouseButton1 then return "MouseButton1" end
	if input.UserInputType == Enum.UserInputType.MouseButton2 then return "MouseButton2" end
	if input.UserInputType == Enum.UserInputType.Keyboard then return input.KeyCode.Name end
	return nil
end

function Bindings.Matches(input: InputObject, action: string): boolean
	return Bindings.FromInput(input) == Bindings.Get(action)
end

function Bindings.Set(action: string, key: string): (boolean, string)
	if not DEFAULTS[action] then return false, "Unknown action." end
	if not ALLOWED[key] or RESERVED[key] then return false, "Choose a letter, number, shift, control or alt; movement keys are reserved." end
	for other in pairs(DEFAULTS) do
		if other ~= action and GROUP[other] == GROUP[action] and Bindings.Get(other) == key then
			return false, "Already used by " .. other .. "."
		end
	end
	local current = Network.Get("InputBindings")
	local copy = if type(current) == "table" then table.clone(current) else table.clone(DEFAULTS)
	copy[action] = key
	Network.SetLocal("InputBindings", copy)
	local player = Players.LocalPlayer
	if player then player:SetAttribute("Keybind_" .. action, key) end
	return true, action .. " bound to " .. Bindings.Label(action) .. "."
end

function Bindings.Reset()
	Network.SetLocal("InputBindings", table.clone(DEFAULTS))
	local player = Players.LocalPlayer
	if player then for action, key in pairs(DEFAULTS) do player:SetAttribute("Keybind_" .. action, key) end end
end

function Bindings.Restore()
	local player = Players.LocalPlayer
	if not player then return end
	-- Validate the entire saved map together so valid key swaps can be restored.
	local map = table.clone(DEFAULTS)
	for action in pairs(DEFAULTS) do
		local saved = player:GetAttribute("Keybind_" .. action)
		if type(saved) == "string" and ALLOWED[saved] and not RESERVED[saved] then map[action] = saved end
	end
	for action, key in pairs(map) do
		for other, otherKey in pairs(map) do
			if action ~= other and GROUP[action] == GROUP[other] and key == otherKey then
				Bindings.Reset()
				return
			end
		end
	end
	Network.SetLocal("InputBindings", map)
end

return Bindings
