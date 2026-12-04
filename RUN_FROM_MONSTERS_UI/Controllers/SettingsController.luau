--!strict
--[[
	RUN FROM MONSTERS UI — Controllers/SettingsController.luau
	Syncs audio SoundGroups (Music, SFX) + Core/UISounds master gain + publishes Setting_* attributes.
]]

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local Core = script.Parent.Parent:WaitForChild("Core")
local UIStore = require(Core:WaitForChild("UIStore"))
local UISounds = require(Core:WaitForChild("UISounds"))
local Trove = require(Core:WaitForChild("Trove"))

local SettingsController = {}

function SettingsController.New()
	local trove = Trove.New()

	local function apply(settings: any)
		if type(settings) ~= "table" then return end
		local master = math.clamp(tonumber(settings.MasterVolume) or 0.8, 0, 1)
		local musicVol = math.clamp(tonumber(settings.MusicVolume) or 0.6, 0, 1)
		local sfxVol = math.clamp(tonumber(settings.SFXVolume) or 0.9, 0, 1)

		UISounds.SetVolume(master, sfxVol)

		for name, vol in pairs({ Music = musicVol, SFX = sfxVol }) do
			local group = SoundService:FindFirstChild(name)
			if group and group:IsA("SoundGroup") then
				group.Volume = master * vol
			end
		end

		local player = Players.LocalPlayer
		if player then
			for k, v in pairs(settings) do
				if type(k) == "string" and (type(v) == "number" or type(v) == "boolean" or type(v) == "string") then
					player:SetAttribute("Setting_" .. k, v)
				end
			end
		end
	end

	local player = Players.LocalPlayer
	local init = table.clone(UIStore.Get("Settings") or {})
	if player then
		for k, def in pairs(init) do
			local saved = player:GetAttribute("Setting_" .. k)
			if saved ~= nil and type(saved) == type(def) then
				init[k] = saved
			end
		end
	end
	UIStore.Set("Settings", init)
	trove:Add(UIStore.OnChange("Settings", apply, true))
	trove:Connect(SoundService.ChildAdded, function(child)
		if child:IsA("SoundGroup") and (child.Name == "Music" or child.Name == "SFX") then
			apply(UIStore.Get("Settings"))
		end
	end)

	return {
		Destroy = function() trove:Destroy() end,
	}
end

return SettingsController
