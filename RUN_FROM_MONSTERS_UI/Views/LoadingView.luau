--!strict
--[[
	RUN FROM MONSTERS UI — Views/LoadingView.luau
	High-impact entry door:
	  - Real ContentProvider:PreloadAsync progress bar & asset counter
	  - Rotating survival & Kaiju combat tips (3.5s cycle)
	  - Spring-snapped dual-blade shutter reveal straight into the lobby
]]

local ContentProvider = game:GetService("ContentProvider")
local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local Spring = require(Core:WaitForChild("Spring"))
local UISounds = require(Core:WaitForChild("UISounds"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local UIKit = require(Core:WaitForChild("UIKit"))
local Trove = require(Core:WaitForChild("Trove"))

local TIPS: { string } = {
	"TIP: Chain Slides and Wall Runs to max out Flow Momentum for burst escape speed.",
	"TIP: Collect 25 Tokyo Coins as a team to force an early Runner Victory!",
	"TIP: Listen for the heartbeat muffle — it intensifies as the Kaiju closes in.",
	"TIP: As the Kaiju, press [R] to cycle between ATOMIC, FLAMES, and SHIN beam modes.",
	"TIP: Smash skyscrapers to reach 55% City Destruction before the timer runs out.",
	"TIP: Watch your peripheral Stamina Arc — save a Dash when it flashes amber!",
}

local LoadingView = {}

function LoadingView.New(playerGui: Instance)
	local trove = Trove.New()
	local gui, root = SafeZone.CreateGui(playerGui, "RFM_Loading", 30, "Overlay")
	gui.Enabled = false
	trove:Add(gui)

	-- Dual-blade shutter doors for spring-snapped reveal into the lobby
	local topDoor = UIKit.New("Frame", {
		Name = "TopShutterDoor",
		Size = UDim2.fromScale(1, 0.5),
		Position = UDim2.fromScale(0, 0),
		BackgroundColor3 = UITheme.Tokens.Surface.Base,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = root,
	})
	local botDoor = UIKit.New("Frame", {
		Name = "BotShutterDoor",
		Size = UDim2.fromScale(1, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		BackgroundColor3 = UITheme.Tokens.Surface.Base,
		BorderSizePixel = 0,
		ZIndex = 1,
		Parent = root,
	})

	local center = UIKit.New("Frame", {
		Name = "LoadingContent",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(520, 290),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = root,
	})

	local ic = IconRegistry.Create("Monster", UDim2.fromOffset(98, 98), UITheme.Colors.MonsterCrimson)
	ic.AnchorPoint = Vector2.new(0.5, 0)
	ic.Position = UDim2.new(0.5, 0, 0, 8)
	ic.Parent = center

	UIKit.StrokedLabel({
		Text = "DEPLOYING TO TOKYO",
		Font = UITheme.Fonts.Display,
		TextSize = 32,
		Position = UDim2.fromOffset(0, 114),
		Size = UDim2.new(1, 0, 0, 40),
		Parent = center,
	})

	local statusLbl = UIKit.StrokedLabel({
		Text = "Preloading Tokyo skyline & Kaiju rigs… 0%",
		Font = UITheme.Fonts.Mono,
		TextSize = 12,
		TextColor3 = UITheme.Tokens.Text.Secondary,
		Position = UDim2.fromOffset(0, 160),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = center,
	})

	-- Progress Track + Fill
	local barTrack = UIKit.New("Frame", {
		Name = "ProgressTrack",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 188),
		Size = UDim2.new(0.88, 0, 0, 14),
		BackgroundColor3 = UITheme.Tokens.Surface.Track,
		BorderSizePixel = 0,
		Parent = center,
	}, { UIKit.Corner(4), UIKit.InkStroke(2, UITheme.Colors.PanelBorder) })

	local barFill = UIKit.New("Frame", {
		Name = "ProgressFill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = UITheme.Chrome.Stroke,
		BorderSizePixel = 0,
		Parent = barTrack,
	}, { UIKit.Corner(4) })

	local tipLbl = UIKit.StrokedLabel({
		Text = TIPS[1],
		Font = UITheme.Fonts.Body,
		TextSize = 13,
		TextColor3 = UITheme.Tokens.Text.Secondary,
		TextWrapped = true,
		Position = UDim2.fromOffset(16, 218),
		Size = UDim2.new(1, -32, 0, 44),
		Parent = center,
	})

	local tipSerial = 0
	local tipIdx = 1

	local function setProgress(alpha01: number, statusText: string?)
		local p = math.clamp(alpha01, 0, 1)
		Spring.Target(barFill, Spring.Presets.Snap.Damping, Spring.Presets.Snap.Frequency, {
			Size = UDim2.fromScale(p, 1),
		})
		statusLbl.Text = string.format("%s  %d%%", statusText or "Preloading Tokyo assets…", math.floor(p * 100 + 0.5))
	end

	local function startTipCycle()
		tipSerial += 1
		local mine = tipSerial
		local function tick()
			if tipSerial ~= mine or not gui.Enabled or not gui.Parent then
				return
			end
			tipLbl.Text = TIPS[tipIdx]
			tipIdx = (tipIdx % #TIPS) + 1
			task.delay(3.5, tick)
		end
		tick()
	end

	local function shutterReveal()
		UISounds.Play("Shutter")
		center.Visible = false
		Spring.Target(topDoor, Spring.Presets.Snap.Damping, Spring.Presets.Snap.Frequency, { Position = UDim2.fromScale(0, -0.55) })
		Spring.Target(botDoor, Spring.Presets.Snap.Damping, Spring.Presets.Snap.Frequency, { Position = UDim2.fromScale(0, 1.05) })
		task.delay(0.32, function()
			if gui.Parent then
				gui.Enabled = false
				topDoor.Position = UDim2.fromScale(0, 0)
				botDoor.Position = UDim2.fromScale(0, 0.5)
				center.Visible = true
			end
		end)
	end

	local function startPreload(assets: { any }?)
		local list = assets or {}
		if #list == 0 then
			setProgress(1, "Skyline ready")
			return
		end
		local total = #list
		local done = 0
		task.spawn(function()
			pcall(function()
				ContentProvider:PreloadAsync(list, function()
					done += 1
					local pct = done / total
					UIStore.Patch({ LoadingProgress = pct, LoadingStatus = string.format("Preloading assets (%d/%d)", done, total) })
					setProgress(pct, string.format("Preloading assets (%d/%d)", done, total))
				end)
			end)
			setProgress(1, "Deployment ready!")
		end)
	end

	trove:Add(UIStore.OnChange("LoadingProgress", function(p)
		setProgress(tonumber(p) or 0, tostring(UIStore.Get("LoadingStatus") or "Preloading Tokyo assets…"))
	end))

	return {
		StartPreload = function(_self, assets: { any }?)
			startPreload(assets)
		end,
		SetVisible = function(_self, v: boolean)
			if v then
				topDoor.Position = UDim2.fromScale(0, 0)
				botDoor.Position = UDim2.fromScale(0, 0.5)
				center.Visible = true
				gui.Enabled = true
				startTipCycle()
			elseif gui.Enabled then
				tipSerial += 1
				shutterReveal()
			end
		end,
		Destroy = function()
			tipSerial += 1
			Spring.Stop(topDoor)
			Spring.Stop(botDoor)
			Spring.Stop(barFill)
			trove:Destroy()
		end,
	}
end

return LoadingView
