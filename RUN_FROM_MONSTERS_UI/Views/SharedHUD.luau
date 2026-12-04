--!strict
--[[
	RUN FROM MONSTERS UI v4 — Views/SharedHUD.luau
	Uses Enum.ScreenInsets.TopbarSafeInsets + UIListLayout HorizontalFlex + AutomaticSize!
	- Round Crest & Currency Pills live DIRECTLY INSIDE the 58px Roblox Topbar strip
	  (to the right of the Unibar — ZERO wasted vertical space and ZERO Unibar overlap!).
	- Dynamically shrinks/adapts across Ultrawide, Desktop, Tablet, and Mobile Phone!
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local SafeZone = require(Core:WaitForChild("SafeZone"))
local UIStore = require(Core:WaitForChild("UIStore"))
local UIAnimator = require(Core:WaitForChild("UIAnimator"))
local Spring = require(Core:WaitForChild("Spring"))
local Juice = require(Core:WaitForChild("Juice"))
local UISounds = require(Core:WaitForChild("UISounds"))
local IconRegistry = require(Core:WaitForChild("IconRegistry"))
local UIKit = require(Core:WaitForChild("UIKit"))
local PerspectiveRig = require(Core:WaitForChild("PerspectiveRig"))
local DistortionFX = require(Core:WaitForChild("DistortionFX"))
local Trove = require(Core:WaitForChild("Trove"))

local SharedHUD = {}

function SharedHUD.New(playerGui: Instance)
	local trove = Trove.New()

	-- ScreenGui #1: LIVES DIRECTLY INSIDE ROBLOX'S 58px TOPBAR SAFE ZONE!
	local topbarGui, topbarSafe = SafeZone.CreateGui(playerGui, "RFM_TopbarHUD", 12, "Topbar")
	-- ScreenGui #2: Standard DeviceSafeInsets HUD for LobbyDock, Toast, KillFeed
	local hudGui, hudSafe = SafeZone.CreateGui(playerGui, "RFM_SharedHUD", 10, "HUD")
	trove:Add(topbarGui)
	trove:Add(hudGui)

	-- Dynamic Flex Row inside TopbarSafeInsets (clears left Unibar automatically!)
	local topRow = UIKit.New("Frame", {
		Name = "TopbarFlexRow",
		Size = UDim2.new(1, -12, 1, 0),
		Position = UDim2.fromOffset(6, 0),
		BackgroundTransparency = 1,
		Parent = topbarSafe,
	}, {
		UIKit.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalFlex = Enum.UIFlexAlignment.SpaceBetween,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	--// 1. ADAPTIVE ROUND CREST (auto-sizes & shrinks smoothly inside Topbar!)
	local crest = UIKit.New("Frame", {
		Name = "TopbarRoundCrest",
		LayoutOrder = 1,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 44),
		BackgroundTransparency = 1,
		Parent = topRow,
	}, {
		UIKit.New("UIFlexItem", { FlexMode = Enum.UIFlexMode.Shrink }),
		UIKit.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	-- Left Wing (Role + Alive; collapses cleanly on MOBILE)
	local leftWing, leftFace = UIKit.BevelPlate({
		Name = "LeftWing",
		Size = UDim2.fromOffset(124, 38),
		Radius = 10,
		Depth = 3,
		Parent = crest,
	})
	leftWing.LayoutOrder = 1
	local roleIconHolder = UIKit.New("Frame", {
		Size = UDim2.fromOffset(26, 26),
		Position = UDim2.new(0, 6, 0.5, -13),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = leftFace,
	})
	local roleLabel = UIKit.StrokedLabel({
		Text = "LOBBY",
		TextSize = 11,
		TextColor3 = UITheme.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(36, 4),
		Size = UDim2.new(1, -40, 0, 15),
		ZIndex = 4,
		Parent = leftFace,
	})
	local aliveLabel = UIKit.StrokedLabel({
		Text = "6 ALIVE",
		TextSize = 9,
		TextColor3 = UITheme.Colors.RunnerCyan,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(36, 19),
		Size = UDim2.new(1, -40, 0, 14),
		ZIndex = 4,
		Parent = leftFace,
	})

	-- Center Timer Crest (always visible!)
	local timerWrap, timerFace = UIKit.BevelPlate({
		Name = "TimerCrest",
		Size = UDim2.fromOffset(96, 44),
		TopColor = Color3.fromHex("#222F4D"),
		BottomColor = Color3.fromHex("#0A0F1D"),
		Radius = 12,
		Depth = 4,
		Parent = crest,
	})
	timerWrap.LayoutOrder = 2
	local accentStrip = UIKit.New("Frame", {
		Size = UDim2.new(1, -14, 0, 3),
		Position = UDim2.fromOffset(7, 2),
		BackgroundColor3 = UITheme.Colors.Gold,
		BorderSizePixel = 0,
		ZIndex = 5,
		Parent = timerFace,
	}, { UIKit.Corner(2) })
	local timerLabel = UIKit.StrokedLabel({
		Text = "30",
		Font = UITheme.Fonts.Display,
		TextSize = 21,
		Position = UDim2.fromOffset(0, 4),
		Size = UDim2.new(1, 0, 0, 22),
		ZIndex = 5,
		Parent = timerFace,
	})
	local phaseLabel = UIKit.StrokedLabel({
		Text = "INTERMISSION",
		TextSize = 8,
		TextColor3 = UITheme.Colors.Gold,
		Position = UDim2.new(0, 0, 1, -14),
		Size = UDim2.new(1, 0, 0, 11),
		ZIndex = 5,
		Parent = timerFace,
	})

	-- Right Wing (City Destruction + Coins; shrinks smoothly on Tablet/Mobile)
	local rightWing, rightFace = UIKit.BevelPlate({
		Name = "RightWing",
		Size = UDim2.fromOffset(186, 38),
		Radius = 10,
		Depth = 3,
		Parent = crest,
	})
	rightWing.LayoutOrder = 3
	local cityLabel = UIKit.StrokedLabel({
		Text = "CITY 0.0%",
		TextSize = 9,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.fromOffset(96, 14),
		ZIndex = 4,
		Parent = rightFace,
	})
	local coinsLabel = UIKit.StrokedLabel({
		Text = "0/25",
		TextSize = 10,
		TextColor3 = UITheme.Colors.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.new(1, -66, 0, 4),
		Size = UDim2.fromOffset(56, 14),
		ZIndex = 4,
		Parent = rightFace,
	})
	local cityMeter = UIKit.TrailingMeter(UDim2.new(1, -20, 0, 10), UITheme.Colors.DangerOrange, rightFace)
	cityMeter.Root.Position = UDim2.fromOffset(10, 22)
	cityMeter.Root.ZIndex = 4
	cityMeter:SetValue(0, true)

	--// 2. AUTO-SIZED CURRENCY PILLS INSIDE TOPBAR (NEVER TRUNCATE!) --------
	local curGroup = UIKit.New("Frame", {
		Name = "TopbarCurrencyGroup",
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 38),
		BackgroundTransparency = 1,
		Parent = topRow,
	}, {
		UIKit.New("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 12),
		}),
	})

	local function makeAutoPill(iconName: string, textColor: Color3): (TextLabel, UIScale, Frame)
		local wrap = UIKit.New("Frame", {
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 32),
			BackgroundColor3 = Color3.fromHex("#151D32"),
			BorderSizePixel = 0,
			Parent = curGroup,
		}, {
			UIKit.Corner(16),
			UIKit.InkStroke(2.5),
			UIKit.Padding(0, 12, 0, 28),
		})
		local sc = UIKit.New("UIScale", { Scale = 1, Parent = wrap })
		local ic = IconRegistry.Create(iconName, UDim2.fromOffset(30, 30), textColor)
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, -34, 0.5, 0)
		ic.ZIndex = 6
		ic.Parent = wrap
		local lbl = UIKit.StrokedLabel({
			Text = "0",
			TextSize = 13,
			TextColor3 = textColor,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 32),
			ZIndex = 5,
			Parent = wrap,
		})
		return lbl, sc, wrap
	end

	local balLabel, balScale, _ = makeAutoPill("Coin", UITheme.Colors.Gold)
	local winLabel, _, winPill = makeAutoPill("Wins", UITheme.Colors.PrimaryText)

	-- Spring Coin Toast (sits cleanly just below the 58px Topbar)
	local toastWrap, toastFace = UIKit.BevelPlate({
		Name = "CoinToast",
		Size = UDim2.fromOffset(190, 34),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 66),
		TopColor = Color3.fromHex("#FBBF24"),
		BottomColor = Color3.fromHex("#D97706"),
		Radius = 14,
		Depth = 4,
		Parent = hudSafe,
	})
	toastWrap.Visible = false
	local toastScale = UIKit.New("UIScale", { Scale = 1, Parent = toastWrap })
	local toastLabel = UIKit.StrokedLabel({ Text = "+1 TOKYO COIN!", TextSize = 13, Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = toastFace })

	--// RESPONSIVE BREAKPOINT ADAPTATION ------------------------------------
	local function applyBreakpoint(m: SafeZone.SafeMetrics)
		local isMobile = m.Breakpoint == "MOBILE"
		local isTablet = m.Breakpoint == "TABLET"
		leftWing.Visible = not isMobile
		winPill.Visible = not isMobile
		rightWing.Size = if isMobile then UDim2.fromOffset(128, 36) elseif isTablet then UDim2.fromOffset(154, 38) else UDim2.fromOffset(186, 38)
		toastWrap.Position = UDim2.new(0.5, 0, 0, m.TopbarHeight + 8)
	end
	applyBreakpoint(SafeZone.GetMetrics())
	trove:Connect(SafeZone.Changed, applyBreakpoint)

	-- Store Bindings
	trove:Add(UIStore.OnChange("PlayerRole", function(role)
		local r = tostring(role or "LOBBY")
		local col = UITheme.GetRoleColor(r)
		roleLabel.Text = r
		roleLabel.TextColor3 = col
		accentStrip.BackgroundColor3 = col
		for _, c in ipairs(roleIconHolder:GetChildren()) do c:Destroy() end
		local icName = if r == "MONSTER" then "Monster" elseif r == "RUNNER" then "Runner" elseif r == "SPECTATOR" then "SpectateCam" else "Lobby"
		IconRegistry.Create(icName, UDim2.fromScale(1, 1), col).Parent = roleIconHolder
	end, true))
	trove:Add(UIStore.OnChange("RoundPhase", function(p)
		phaseLabel.Text = tostring(p or "INTERMISSION")
		phaseLabel.TextColor3 = UITheme.GetPhaseColor(tostring(p or "INTERMISSION"))
	end, true))
	trove:Add(UIStore.OnChange("RoundTimeRemaining", function(t)
		timerLabel.Text = UITheme.FormatTime(tonumber(t) or 0)
		timerLabel.TextColor3 = if (tonumber(t) or 99) <= 10 then UITheme.Colors.MonsterCrimson else UITheme.Colors.PrimaryText
	end, true))
	trove:Add(UIStore.OnChange("CityDestruction", function(d)
		local val = tonumber(d) or 0
		local maxD = tonumber(UIStore.Get("CityDestructionMax")) or 55
		cityLabel.Text = string.format("CITY %s", UITheme.FormatPercent(val))
		cityMeter:SetValue(val / math.max(1, maxD))
	end, true))
	trove:Add(UIStore.OnChange("RunnerCoins", function(c)
		coinsLabel.Text = string.format("%d/%d", math.floor(tonumber(c) or 0), math.floor(tonumber(UIStore.Get("RunnerCoinsMax")) or 25))
	end, true))
	trove:Add(UIStore.OnChange("AliveRunnerCount", function(n)
		aliveLabel.Text = string.format("%d ALIVE", math.floor(tonumber(n) or 0))
	end, true))
	local prevBal = tonumber(UIStore.Get("CurrencyBalance")) or 0
	trove:Add(UIStore.OnChange("CurrencyBalance", function(b)
		local nextBal = tonumber(b) or 0
		Juice.RollNumber(balLabel, prevBal, nextBal, 0.35, UITheme.FormatNumber)
		prevBal = nextBal
		Spring.Impulse(balScale, "Scale", 2.4, 0.45, 7)
	end, true))
	trove:Add(UIStore.OnChange("Wins", function(w)
		winLabel.Text = UITheme.FormatNumber(tonumber(w) or 0)
	end, true))

	local toastSerial = 0
	trove:Add(UIStore.OnEvent("CoinCollected", function(payload)
		UISounds.Play("Coin", 1.1)
		toastSerial += 1
		local mine = toastSerial
		toastLabel.Text = string.format("+%d TOKYO COIN!", if type(payload) == "table" and payload.Amount then payload.Amount else 1)
		toastWrap.Visible = true
		toastScale.Scale = 0.72
		Spring.Target(toastScale, 0.5, 6, { Scale = 1 })
		Juice.Burst(hudSafe, UDim2.new(0.5, 0, 0, 82), { UITheme.Colors.Gold, UITheme.Colors.RunnerCyan, Color3.new(1, 1, 1) }, 10)
		DistortionFX.ChromaticPulse(0.24, 0.2)
		PerspectiveRig.AddImpulse(Vector3.new(0, 0.03, 0.04), Vector3.new(-1.5, 0, 0))
		task.delay(1.4, function()
			if toastSerial == mine and toastWrap.Parent then toastWrap.Visible = false end
		end)
	end))
	trove:Add(UIStore.OnEvent("DamageTaken", function()
		UISounds.Play("Hit")
		UIAnimator.Shake(crest, 5, 0.2)
		DistortionFX.ChromaticPulse(0.82, 0.32)
		PerspectiveRig.AddImpulse(Vector3.new(0, -0.05, -0.12), Vector3.new(4, -3, 5))
	end))

	return {
		Root = hudGui,
		TopbarGui = topbarGui,
		SafeRoot = hudSafe,
		Destroy = function() trove:Destroy() end,
	}
end

return SharedHUD
