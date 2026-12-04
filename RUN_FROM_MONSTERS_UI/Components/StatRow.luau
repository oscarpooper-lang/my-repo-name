--!strict
--[[
	RUN FROM MONSTERS UI — Components/StatRow.luau
	Atomic telemetry / results stat row with optional odometer count-up ticker.
]]

local Root = script.Parent.Parent
local Core = Root:WaitForChild("Core")
local UITheme = require(Core:WaitForChild("UITheme"))
local Juice = require(Core:WaitForChild("Juice"))
local Trove = require(Core:WaitForChild("Trove"))

export type StatRowOptions = {
	Label: string,
	ValueText: string?,
	Accent: Color3?,
	Height: number?,
	Parent: Instance?,
}

export type StatRowHandle = {
	Root: Frame,
	ValueLabel: TextLabel,
	SetValue: (self: StatRowHandle, text: string) -> (),
	RollValue: (self: StatRowHandle, fromVal: number, toVal: number, duration: number?, formatter: ((number) -> string)?) -> (),
	Destroy: (self: StatRowHandle) -> (),
}

local StatRow = {}

function StatRow.New(opts: StatRowOptions): StatRowHandle
	local trove = Trove.New()
	local accent = opts.Accent or UITheme.Tokens.Text.Primary

	local row = Instance.new("Frame")
	row.Name = "StatRow_" .. opts.Label
	row.Size = UDim2.new(1, 0, 0, opts.Height or 34)
	row.BackgroundColor3 = UITheme.Tokens.Surface.Elevated
	row.BorderSizePixel = 0
	row.Parent = opts.Parent
	trove:Add(row)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, UITheme.Tokens.Radius.Small)
	corner.Parent = row

	local stroke = Instance.new("UIStroke")
	stroke.Color = UITheme.Tokens.Surface.Border
	stroke.Thickness = UITheme.Tokens.Stroke.Thin
	stroke.Parent = row

	local keyLbl = Instance.new("TextLabel")
	keyLbl.BackgroundTransparency = 1
	keyLbl.Position = UDim2.fromOffset(12, 0)
	keyLbl.Size = UDim2.new(0.55, -12, 1, 0)
	keyLbl.Font = UITheme.Fonts.Header
	keyLbl.Text = opts.Label
	keyLbl.TextSize = 12
	keyLbl.TextColor3 = UITheme.Tokens.Text.Secondary
	keyLbl.TextXAlignment = Enum.TextXAlignment.Left
	keyLbl.Parent = row

	local valLbl = Instance.new("TextLabel")
	valLbl.BackgroundTransparency = 1
	valLbl.Position = UDim2.new(0.55, 0, 0, 0)
	valLbl.Size = UDim2.new(0.45, -12, 1, 0)
	valLbl.Font = UITheme.Fonts.DisplayBold
	valLbl.Text = opts.ValueText or "0"
	valLbl.TextSize = 14
	valLbl.TextColor3 = accent
	valLbl.TextXAlignment = Enum.TextXAlignment.Right
	valLbl.Parent = row

	local sc = Instance.new("UIScale")
	sc.Scale = 1
	sc.Parent = valLbl

	return {
		Root = row,
		ValueLabel = valLbl,
		SetValue = function(_self, text: string)
			valLbl.Text = text
		end,
		RollValue = function(_self, fromVal: number, toVal: number, duration: number?, formatter: ((number) -> string)?)
			Juice.RollNumber(valLbl, fromVal, toVal, duration, formatter)
		end,
		Destroy = function()
			trove:Destroy()
		end,
	}
end

return StatRow
