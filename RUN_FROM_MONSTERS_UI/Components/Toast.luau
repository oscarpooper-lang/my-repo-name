--!strict
--[[
	RUN FROM MONSTERS UI — Components/Toast.luau
	Atomic spring-popping toast notification stack with semantic tones (Success, Warning, Error, Gold, Muted).
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local Spring = require(Core:WaitForChild("Spring"))
local UISounds = require(Core:WaitForChild("UISounds"))
local Trove = require(Core:WaitForChild("Trove"))

export type ToastTone = "Success" | "Warning" | "Error" | "Gold" | "Muted"

export type ToastHandle = {
	Root: Frame,
	Show: (self: ToastHandle, text: string, tone: ToastTone?, duration: number?) -> (),
	Destroy: (self: ToastHandle) -> (),
}

local TONE_COLORS: { [string]: Color3 } = {
	Success = UITheme.Colors.SuccessGreen,
	Warning = UITheme.Colors.WarningAmber,
	Error   = UITheme.Colors.MonsterCrimson,
	Gold    = UITheme.Colors.Gold,
	Muted   = UITheme.Colors.NeutralSilver,
}

local Toast = {}

function Toast.New(parent: Instance): ToastHandle
	local trove = Trove.New()

	local wrap = Instance.new("Frame")
	wrap.Name = "AtomicToast"
	wrap.AnchorPoint = Vector2.new(0.5, 0)
	wrap.Position = UDim2.new(0.5, 0, 0, 68)
	wrap.Size = UDim2.fromOffset(300, 38)
	wrap.BackgroundColor3 = UITheme.Tokens.Surface.Elevated
	wrap.BorderSizePixel = 0
	wrap.Visible = false
	wrap.ZIndex = UITheme.ZIndex.Toast
	wrap.Parent = parent
	trove:Add(wrap)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = wrap

	local stroke = Instance.new("UIStroke")
	stroke.Color = UITheme.Colors.Gold
	stroke.Thickness = UITheme.Tokens.Stroke.Medium
	stroke.Parent = wrap

	local sc = Instance.new("UIScale")
	sc.Scale = 1
	sc.Parent = wrap

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -24, 1, 0)
	lbl.Position = UDim2.fromOffset(12, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = UITheme.Fonts.Header
	lbl.Text = ""
	lbl.TextSize = 13
	lbl.TextColor3 = UITheme.Tokens.Text.Primary
	lbl.Parent = wrap

	local serial = 0

	return {
		Root = wrap,
		Show = function(_self, text: string, tone: ToastTone?, duration: number?)
			serial += 1
			local mine = serial
			local col = TONE_COLORS[tone or "Gold"] or UITheme.Colors.Gold
			stroke.Color = col
			lbl.TextColor3 = col
			lbl.Text = text
			wrap.Visible = true
			sc.Scale = 0.72
			Spring.Target(sc, Spring.Presets.Modal.Damping, Spring.Presets.Modal.Frequency, { Scale = 1 })
			if tone == "Error" then
				UISounds.Play("Error")
			elseif tone == "Success" then
				UISounds.Play("Buy")
			else
				UISounds.Play("Tick")
			end
			task.delay(duration or 2.2, function()
				if serial == mine and wrap.Parent then
					wrap.Visible = false
				end
			end)
		end,
		Destroy = function()
			serial += 1
			trove:Destroy()
		end,
	}
end

return Toast
