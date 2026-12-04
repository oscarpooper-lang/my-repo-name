--!strict
--[[
	RUN FROM MONSTERS UI — Views/ResultsView.luau
	High-retention round wrap modal with:
	  - Animated XP & Coin count-up tickers (Components/StatRow + Juice.RollNumber)
	  - Staggered 35ms stat row cascade + victory spark burst
	  - Instant-Requeue flow with live auto-requeue countdown + Return to Lobby button
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local Components = Root:WaitForChild("Components")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local Spring = require(Core:WaitForChild("Spring"))
local Juice = require(Core:WaitForChild("Juice"))
local UISounds = require(Core:WaitForChild("UISounds"))
local UIKit = require(Core:WaitForChild("UIKit"))
local Trove = require(Core:WaitForChild("Trove"))
local StatRow = require(Components:WaitForChild("StatRow"))
local GameBridge = require(Root:WaitForChild("GameBridge"))

local ResultsView = {}

function ResultsView.New(playerGui: Instance)
	local trove = Trove.New()
	local gui, safe = SafeZone.CreateGui(playerGui, "RFM_Results", 25, "Modal")
	gui.Enabled = false
	trove:Add(gui)

	local panel = UIKit.Panel({
		Name = "ResultsPanel",
		Size = UDim2.fromOffset(560, 410),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Accent = UITheme.Colors.Gold,
		Radius = 16,
		Parent = safe,
	})
	local panelScale = UIKit.New("UIScale", { Scale = 1, Parent = panel })

	local winner = UIKit.StrokedLabel({
		Text = "ROUND COMPLETE",
		Font = UITheme.Fonts.Display,
		TextSize = 32,
		TextColor3 = UITheme.Colors.Gold,
		Position = UDim2.fromOffset(18, 18),
		Size = UDim2.new(1, -36, 0, 42),
		Parent = panel,
	})
	local reason = UIKit.StrokedLabel({
		Text = "",
		Font = UITheme.Fonts.Body,
		TextSize = 13,
		TextColor3 = UITheme.Tokens.Text.Secondary,
		Position = UDim2.fromOffset(18, 62),
		Size = UDim2.new(1, -36, 0, 24),
		Parent = panel,
	})

	-- Staggered StatRows container
	local rowsHost = UIKit.New("Frame", {
		Name = "StatsList",
		Position = UDim2.fromOffset(20, 96),
		Size = UDim2.new(1, -40, 0, 200),
		BackgroundTransparency = 1,
		Parent = panel,
	}, {
		UIKit.New("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local xpRow = trove:Add(StatRow.New({ Label = "XP EARNED", ValueText = "+0 XP", Accent = UITheme.Colors.RunnerCyan, Height = 38, Parent = rowsHost }))
	local coinRow = trove:Add(StatRow.New({ Label = "COINS EARNED", ValueText = "+0", Accent = UITheme.Colors.Gold, Height = 38, Parent = rowsHost }))
	local cityRow = trove:Add(StatRow.New({ Label = "CITY DESTRUCTION", ValueText = "0.0%", Accent = UITheme.Colors.DangerOrange, Height = 38, Parent = rowsHost }))
	local survivedRow = trove:Add(StatRow.New({ Label = "RUNNERS REMAINING", ValueText = "0", Accent = UITheme.Colors.SuccessGreen, Height = 38, Parent = rowsHost }))

	-- Action Buttons Row (Instant Requeue + Return to Lobby)
	local btnRow = UIKit.New("Frame", {
		Name = "ActionButtons",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.new(1, -40, 0, 50),
		BackgroundTransparency = 1,
		Parent = panel,
	})

	local requeueBtn = trove:Add(UIKit.BevelButton({
		Name = "InstantRequeueBtn",
		Text = "INSTANT REQUEUE (8s)",
		Icon = "Refresh",
		TopColor = UITheme.Colors.SuccessGreen,
		Size = UDim2.new(0.56, -6, 0, 48),
		Position = UDim2.fromOffset(0, 0),
		Parent = btnRow,
		OnClick = function()
			GameBridge.RequestInstantRequeue()
		end,
	}))
	SafeZone.EnforceTouchTarget(requeueBtn.Root, 48)

	local lobbyBtn = trove:Add(UIKit.BevelButton({
		Name = "ReturnLobbyBtn",
		Text = "LOBBY",
		Icon = "ExitLobby",
		TopColor = UITheme.Colors.Gold,
		Size = UDim2.new(0.44, -6, 0, 48),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Parent = btnRow,
		OnClick = function()
			GameBridge.RequestReturnToLobby()
		end,
	}))
	SafeZone.EnforceTouchTarget(lobbyBtn.Root, 48)

	local requeueSerial = 0

	local function startRequeueCountdown()
		requeueSerial += 1
		local mine = requeueSerial
		task.spawn(function()
			for sec = 8, 1, -1 do
				if requeueSerial ~= mine or not gui.Enabled or not gui.Parent then return end
				requeueBtn:SetText(string.format("INSTANT REQUEUE (%ds)", sec))
				task.wait(1)
			end
			if requeueSerial == mine and gui.Enabled and gui.Parent then
				requeueBtn:SetText("REQUEUEING…")
				GameBridge.RequestInstantRequeue()
			end
		end)
	end

	local function refresh(animate: boolean)
		local r = UIStore.Get("RoundResults")
		local xpEarned = 250
		local coinsEarned = 75
		local destruction = tonumber(UIStore.Get("CityDestruction")) or 0
		local alive = math.floor(tonumber(UIStore.Get("AliveRunnerCount")) or 0)

		if type(r) == "table" then
			winner.Text = tostring(r.Winner or "ROUND COMPLETE")
			reason.Text = tostring(r.Reason or "")
			xpEarned = math.floor(tonumber(r.XPEarned) or xpEarned)
			coinsEarned = math.floor(tonumber(r.CoinsEarned) or coinsEarned)
			if type(r.CityDestruction) == "number" then destruction = r.CityDestruction end
			if type(r.AliveRunners) == "number" then alive = math.floor(r.AliveRunners) end
		else
			winner.Text = "RUNNERS VICTORY"
			reason.Text = "25 Tokyo Coins collected before 55% destruction!"
		end

		if animate then
			panelScale.Scale = 0.86
			Spring.Target(panelScale, Spring.Presets.Modal.Damping, Spring.Presets.Modal.Frequency, { Scale = 1 })
			Juice.CascadeIn({ xpRow.Root, coinRow.Root, cityRow.Root, survivedRow.Root }, UITheme.Springs.CascadeStep)
			xpRow:RollValue(0, xpEarned, 0.75, function(v) return "+" .. UITheme.FormatNumber(v) .. " XP" end)
			coinRow:RollValue(0, coinsEarned, 0.85, function(v) return "+" .. UITheme.FormatNumber(v) .. " C" end)
			cityRow:RollValue(0, destruction, 0.65, function(v) return UITheme.FormatPercent(v) end)
			survivedRow:SetValue(tostring(alive) .. " ALIVE")
			UISounds.Play("Victory")
			Juice.Burst(safe, UDim2.fromScale(0.5, 0.34), { UITheme.Colors.Gold, UITheme.Colors.RunnerCyan, UITheme.Colors.SuccessGreen }, 16)
		else
			xpRow:SetValue("+" .. UITheme.FormatNumber(xpEarned) .. " XP")
			coinRow:SetValue("+" .. UITheme.FormatNumber(coinsEarned) .. " C")
			cityRow:SetValue(UITheme.FormatPercent(destruction))
			survivedRow:SetValue(tostring(alive) .. " ALIVE")
		end
	end

	trove:Add(UIStore.OnChange("RoundResults", function()
		if gui.Enabled then refresh(true) end
	end))

	return {
		SetVisible = function(_self, v: boolean)
			gui.Enabled = v
			if v then
				refresh(true)
				startRequeueCountdown()
			else
				requeueSerial += 1
			end
		end,
		Destroy = function()
			requeueSerial += 1
			trove:Destroy()
		end,
	}
end

return ResultsView
