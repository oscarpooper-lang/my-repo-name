--!strict
--[[
	RUN FROM MONSTERS UI — Core/UITheme.luau
	Lone source of truth for semantic design tokens, Role Palette Swap,
	typography scale, motion language, layout constants, and formatters.
]]

export type RoleName = "RUNNER" | "MONSTER" | "SPECTATOR" | "LOBBY"
export type PhaseName = "WAITING" | "INTERMISSION" | "DEPLOYING" | "ACTIVE" | "ENDED"
export type RarityName = "Common" | "Rare" | "Epic" | "Mythic"

export type RolePalette = {
	Role: RoleName,
	SurfaceBase: Color3,
	SurfaceElevated: Color3,
	SurfaceStroke: Color3,
	Accent: Color3,
	AccentGlow: Color3,
	DangerPulse: Color3,
	TextPrimary: Color3,
	TextMuted: Color3,
	VignetteTint: Color3,
}

local UITheme = {}

--// CORE PALETTE ------------------------------------------------------------
UITheme.Colors = {
	Background     = Color3.fromHex("#06080F"),
	Panel          = Color3.fromHex("#0C101A"),
	PanelElevated  = Color3.fromHex("#131A2A"),
	PanelLight     = Color3.fromHex("#162032"),
	PanelBorder    = Color3.fromHex("#243049"),
	DeepOutline    = Color3.fromHex("#0A081C"),
	TrackDark      = Color3.fromHex("#070B14"),
	Titanium       = Color3.fromHex("#1A2233"),
	Obsidian       = Color3.fromHex("#140A12"),
	Glass          = Color3.fromHex("#101827"),

	PrimaryText    = Color3.fromHex("#F8FAFC"),
	SecondaryText  = Color3.fromHex("#94A3B8"),
	MutedText      = Color3.fromHex("#64748B"),

	RunnerCyan     = Color3.fromHex("#48E0FF"),
	MonsterCrimson = Color3.fromHex("#FF4E5C"),
	BloodRed       = Color3.fromHex("#A3121F"),
	SignalRed      = Color3.fromHex("#E8263A"),
	Gold           = Color3.fromHex("#FFD440"),
	Purple         = Color3.fromHex("#B86BFF"),
	MomentumPink   = Color3.fromHex("#FF3B9A"),
	SuccessGreen   = Color3.fromHex("#38F29A"),
	HealthGreen    = Color3.fromHex("#38F29A"),
	DangerOrange   = Color3.fromHex("#FF7A1A"),
	BeamBlue       = Color3.fromHex("#7DD3FC"),
	WarningAmber   = Color3.fromHex("#FFB020"),
	NeutralSilver  = Color3.fromHex("#CBD5E1"),
	Shadow         = Color3.fromHex("#000000"),

	FillCyan       = Color3.fromHex("#22D3EE"),
	FillRed        = Color3.fromHex("#EF4444"),
	FillGold       = Color3.fromHex("#F59E0B"),
	FillPurple     = Color3.fromHex("#A855F7"),
	FillPink       = Color3.fromHex("#EC4899"),
	FillGreen      = Color3.fromHex("#22C55E"),
}

--// SEMANTIC DESIGN TOKENS (Single Source of Truth) -------------------------
UITheme.Tokens = {
	Surface = {
		Base     = UITheme.Colors.Background,
		Panel    = UITheme.Colors.Panel,
		Elevated = UITheme.Colors.PanelElevated,
		Track    = UITheme.Colors.TrackDark,
		Border   = UITheme.Colors.PanelBorder,
		Outline  = UITheme.Colors.DeepOutline,
	},
	Danger = {
		Pulse    = UITheme.Colors.MonsterCrimson,
		Warning  = UITheme.Colors.WarningAmber,
		Heat     = UITheme.Colors.DangerOrange,
	},
	Monster = {
		Accent   = UITheme.Colors.MonsterCrimson,
		Surface  = Color3.fromHex("#160A10"),
		Elevated = Color3.fromHex("#241019"),
		Border   = Color3.fromHex("#5A1D2B"),
		Glow     = Color3.fromHex("#FF7A85"),
	},
	Runner = {
		Accent   = UITheme.Colors.RunnerCyan,
		Surface  = Color3.fromHex("#0A1220"),
		Elevated = Color3.fromHex("#121E33"),
		Border   = Color3.fromHex("#1E3A5F"),
		Glow     = Color3.fromHex("#7EEBFF"),
	},
	Text = {
		Primary   = UITheme.Colors.PrimaryText,
		Secondary = UITheme.Colors.SecondaryText,
		Muted     = UITheme.Colors.MutedText,
	},
	Stroke = {
		Thin   = 1.5,
		Medium = 2.5,
		Thick  = 3.5,
	},
	Radius = {
		Small  = 6,
		Medium = 10,
		Large  = 14,
		Pill   = 99,
	},
	Shadow = {
		Color = UITheme.Colors.Shadow,
		Alpha = 0.45,
	},
	Typography = {
		Display = 34,
		Title   = 22,
		Heading = 16,
		Body    = 13,
		Caption = 11,
		Micro   = 9,
	},
}

--// HORROR CHROME (lobby chrome / modal frames / tab bar — UNMASKED reference)
-- Role identities (Runner cyan, Monster crimson) are preserved in-round; this
-- table governs the shared crimson/black/gold art direction around them.
UITheme.Chrome = {
	Strip       = UITheme.Colors.BloodRed,
	StripBright = UITheme.Colors.SignalRed,
	Stroke      = UITheme.Colors.SignalRed,
	TabActive   = UITheme.Colors.Gold,
	TabActiveInk = Color3.fromHex("#241A05"),
	TabIdle     = Color3.fromHex("#141B30"),
	TabIdleHi   = Color3.fromHex("#1E2947"),
	FaceTop     = Color3.fromHex("#10182E"),
	FaceBottom  = Color3.fromHex("#080C16"),
	NotchRed    = UITheme.Colors.SignalRed,
}

--// ROLE PALETTE SWAP (Cold Tactical Slate-Cyan vs Scorched Crimson-Obsidian)
UITheme.RolePalettes = {
	RUNNER = {
		Role            = "RUNNER",
		SurfaceBase     = Color3.fromHex("#080E1A"),
		SurfaceElevated = Color3.fromHex("#111C30"),
		SurfaceStroke   = Color3.fromHex("#1F3C63"),
		Accent          = Color3.fromHex("#48E0FF"),
		AccentGlow      = Color3.fromHex("#8BF0FF"),
		DangerPulse     = Color3.fromHex("#FF4E5C"),
		TextPrimary     = Color3.fromHex("#F0F9FF"),
		TextMuted       = Color3.fromHex("#7FA3C4"),
		VignetteTint    = Color3.fromHex("#FF2E43"),
	},
	MONSTER = {
		Role            = "MONSTER",
		SurfaceBase     = Color3.fromHex("#12080C"),
		SurfaceElevated = Color3.fromHex("#221017"),
		SurfaceStroke   = Color3.fromHex("#5C1E2B"),
		Accent          = Color3.fromHex("#FF4E5C"),
		AccentGlow      = Color3.fromHex("#FF8A65"),
		DangerPulse     = Color3.fromHex("#FF7A1A"),
		TextPrimary     = Color3.fromHex("#FFF1F2"),
		TextMuted       = Color3.fromHex("#C28A94"),
		VignetteTint    = Color3.fromHex("#FF4E5C"),
	},
	SPECTATOR = {
		Role            = "SPECTATOR",
		SurfaceBase     = Color3.fromHex("#0B0F17"),
		SurfaceElevated = Color3.fromHex("#161D2C"),
		SurfaceStroke   = Color3.fromHex("#334155"),
		Accent          = Color3.fromHex("#CBD5E1"),
		AccentGlow      = Color3.fromHex("#F8FAFC"),
		DangerPulse     = Color3.fromHex("#FF4E5C"),
		TextPrimary     = Color3.fromHex("#F8FAFC"),
		TextMuted       = Color3.fromHex("#94A3B8"),
		VignetteTint    = Color3.fromHex("#0F172A"),
	},
	LOBBY = {
		Role            = "LOBBY",
		SurfaceBase     = Color3.fromHex("#0C101A"),
		SurfaceElevated = Color3.fromHex("#151E32"),
		SurfaceStroke   = Color3.fromHex("#2A3958"),
		Accent          = Color3.fromHex("#FFD440"),
		AccentGlow      = Color3.fromHex("#FDE68A"),
		DangerPulse     = Color3.fromHex("#FF4E5C"),
		TextPrimary     = Color3.fromHex("#F8FAFC"),
		TextMuted       = Color3.fromHex("#94A3B8"),
		VignetteTint    = Color3.fromHex("#06080F"),
	},
} :: { [string]: RolePalette }

local _activeRole: string = "LOBBY"
local _paletteListeners: { [any]: (palette: RolePalette) -> () } = {}

function UITheme.GetRolePalette(role: string?): RolePalette
	local key = string.upper(tostring(role or _activeRole))
	return UITheme.RolePalettes[key] or UITheme.RolePalettes.LOBBY
end

function UITheme.ApplyRolePalette(role: string): RolePalette
	local key = string.upper(tostring(role or "LOBBY"))
	local palette = UITheme.RolePalettes[key] or UITheme.RolePalettes.LOBBY
	if key == _activeRole then
		return palette
	end
	_activeRole = palette.Role
	for _, fn in pairs(_paletteListeners) do
		task.spawn(fn, palette)
	end
	return palette
end

function UITheme.OnPaletteChanged(fn: (palette: RolePalette) -> (), fireImmediately: boolean?): { Disconnect: () -> () }
	local token = newproxy(false)
	_paletteListeners[token] = fn
	if fireImmediately then
		task.spawn(fn, UITheme.GetRolePalette(_activeRole))
	end
	return {
		Disconnect = function()
			_paletteListeners[token] = nil
		end,
	}
end

--// MATERIALS ---------------------------------------------------------------
UITheme.Materials = {
	Titanium   = Enum.Material.Metal,
	Obsidian   = Enum.Material.Slate,
	Glass      = Enum.Material.Glass,
	Neon       = Enum.Material.Neon,
	Smooth     = Enum.Material.SmoothPlastic,
	Metal      = Enum.Material.Metal,
	Slate      = Enum.Material.Slate,
	Diamond    = Enum.Material.DiamondPlate,
	Corroded   = Enum.Material.CorrodedMetal,
	ForceField = Enum.Material.ForceField,
}

--// TYPOGRAPHY --------------------------------------------------------------
-- SafeFont: dynamic Enum lookup with fallback. The offline mocks accept any
-- name, so a typo here would only explode in Studio — pcall keeps that loud
-- failure a quiet fallback instead.
function UITheme.SafeFont(name: string, fallback: Enum.Font): Enum.Font
	local ok, got = pcall(function()
		return (Enum.Font :: any)[name]
	end)
	if ok and typeof(got) == "EnumItem" then
		return got
	end
	return fallback
end

local CONDENSED = UITheme.SafeFont("Oswald", Enum.Font.GothamBlack)

UITheme.Fonts = {
	Display      = CONDENSED,
	DisplayBold  = Enum.Font.GothamBlack,
	DisplayHeavy = CONDENSED,
	Condensed    = CONDENSED,
	Header       = Enum.Font.GothamBold,
	Body         = Enum.Font.GothamMedium,
	BodyMedium   = Enum.Font.GothamMedium,
	BodySemibold = Enum.Font.GothamMedium,
	Regular      = Enum.Font.Gotham,
	Small        = Enum.Font.GothamMedium,
	Number       = Enum.Font.GothamBlack,
	NumberMono   = Enum.Font.Code,
	Mono         = Enum.Font.Code,
}

UITheme.TextSizes = {
	Announcement = 42,
	RoleTitle    = 36,
	AbilityName  = 16,
	Countdown    = 28,
	Reward       = 22,
	Header       = 20,
	Body         = 14,
	Label        = 12,
	Small        = 11,
	Tiny         = 10,
	MobileBody   = 13,
	MobileLabel  = 11,
}

--// MOTION & SPRING LANGUAGE ------------------------------------------------
UITheme.Motion = {
	Press      = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Rebound    = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Hover      = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	ModalIn    = TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	ModalOut   = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	Meter      = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	ToastIn    = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	BannerIn   = TweenInfo.new(0.38, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	-- Legacy descriptor compatibility
	ButtonPress   = { Time = 0.09, Style = Enum.EasingStyle.Quad, Direction = Enum.EasingDirection.Out },
	ButtonRebound = { Time = 0.15, Style = Enum.EasingStyle.Back, Direction = Enum.EasingDirection.Out },
	IconActivate  = { Time = 0.20, Style = Enum.EasingStyle.Back, Direction = Enum.EasingDirection.Out },
	Tab           = { Time = 0.19, Style = Enum.EasingStyle.Quad, Direction = Enum.EasingDirection.Out },
	ModalEnter    = { Time = 0.27, Style = Enum.EasingStyle.Quint, Direction = Enum.EasingDirection.Out },
	ModalExit     = { Time = 0.18, Style = Enum.EasingStyle.Quad, Direction = Enum.EasingDirection.In },
	Announcement  = { Time = 0.45, Style = Enum.EasingStyle.Back, Direction = Enum.EasingDirection.Out },
	Toast         = { Time = 0.28, Style = Enum.EasingStyle.Back, Direction = Enum.EasingDirection.Out },
	PanelOpen     = { Time = 0.25, Style = Enum.EasingStyle.Quint, Direction = Enum.EasingDirection.Out },
	PanelClose    = { Time = 0.16, Style = Enum.EasingStyle.Quad, Direction = Enum.EasingDirection.In },
}

UITheme.Springs = {
	Hover       = { Damping = 0.72, Frequency = 18 },
	Press       = { Damping = 0.75, Frequency = 24 },
	Modal       = { Damping = 0.68, Frequency = 14 },
	Snap        = { Damping = 0.80, Frequency = 22 },
	Slam        = { Damping = 0.52, Frequency = 12 },
	CascadeStep = 0.035,
	HoverLiftPx = 2,
	PressScale  = 0.94,
}

UITheme.Layout = {
	RoundBarDesktop   = UDim2.fromOffset(560, 76),
	RoundBarMobile    = UDim2.fromOffset(340, 64),
	ShopModal         = UDim2.fromOffset(900, 600),
	SettingsModal     = UDim2.fromOffset(720, 520),
	ResultsModal      = UDim2.fromOffset(680, 560),
	DockWidth         = 220,
	DockWidthMobile   = 64,
	AbilitySlot       = UDim2.fromOffset(92, 92),
	AbilitySlotMobile = UDim2.fromOffset(72, 72),
	TouchTargetMin    = 48,
	CornerRadius      = 8,
	CornerRadiusSmall = 6,
	StrokeThickness   = 1.5,
	SafePadding       = 12,
}

UITheme.ZIndex = {
	Background      = 1,
	Panel           = 10,
	Content         = 20,
	Accent          = 30,
	Overlay         = 40,
	Modal           = 100,
	ModalContent    = 110,
	Toast           = 200,
	Announcement    = 300,
	Curtain         = 400,
	PreviewSwitcher = 500,
}

UITheme.RoleColors = {
	RUNNER    = UITheme.Colors.RunnerCyan,
	MONSTER   = UITheme.Colors.MonsterCrimson,
	SPECTATOR = UITheme.Colors.NeutralSilver,
	LOBBY     = UITheme.Colors.Gold,
}

UITheme.RoleLabels = {
	RUNNER    = "RUNNER",
	MONSTER   = "MONSTER",
	SPECTATOR = "SPECTATOR",
	LOBBY     = "LOBBY",
}

UITheme.PhaseColors = {
	WAITING      = UITheme.Colors.SecondaryText,
	INTERMISSION = UITheme.Colors.Gold,
	DEPLOYING    = UITheme.Colors.RunnerCyan,
	ACTIVE       = UITheme.Colors.SuccessGreen,
	ENDED        = UITheme.Colors.MonsterCrimson,
}

UITheme.RarityColors = {
	Common = UITheme.Colors.NeutralSilver,
	Rare   = UITheme.Colors.RunnerCyan,
	Epic   = UITheme.Colors.Purple,
	Mythic = Color3.fromHex("#FF6B35"),
}

UITheme.RarityOrder = { "Common", "Rare", "Epic", "Mythic" }

UITheme.MovementStates = {
	IDLE        = { Label = "IDLE",        Color = UITheme.Colors.SecondaryText },
	WALK        = { Label = "WALK",        Color = UITheme.Colors.RunnerCyan },
	SPRINT      = { Label = "SPRINT",      Color = UITheme.Colors.RunnerCyan },
	SLIDE       = { Label = "SLIDE",       Color = UITheme.Colors.MomentumPink },
	WALL_RUN    = { Label = "WALL RUN",    Color = Color3.fromHex("#22D3EE") },
	VAULT       = { Label = "VAULT",       Color = UITheme.Colors.Gold },
	DOUBLE_JUMP = { Label = "DOUBLE JUMP", Color = UITheme.Colors.Purple },
	MANTLE      = { Label = "MANTLE",      Color = UITheme.Colors.SuccessGreen },
	DODGE       = { Label = "DODGE",       Color = UITheme.Colors.Gold },
}

UITheme.BeamModes = {
	ATOMIC = { Label = "ATOMIC", Color = UITheme.Colors.BeamBlue,     Icon = "Beam" },
	FLAMES = { Label = "FLAMES", Color = UITheme.Colors.DangerOrange, Icon = "Flame" },
	SHIN   = { Label = "SHIN",   Color = UITheme.Colors.Purple,       Icon = "Radiation" },
}

UITheme.BeamStates = {
	READY      = { Label = "READY",      Color = UITheme.Colors.BeamBlue },
	CHARGING   = { Label = "CHARGING",   Color = UITheme.Colors.RunnerCyan },
	FIRING     = { Label = "FIRING",     Color = Color3.fromHex("#E0F2FE") },
	COOLING    = { Label = "COOLING",    Color = UITheme.Colors.SecondaryText },
	RECHARGING = { Label = "RECHARGING", Color = UITheme.Colors.Gold },
}

--// HELPERS & FORMATTERS ----------------------------------------------------
function UITheme.GetColor(name: string): Color3
	return (UITheme.Colors :: any)[name] or UITheme.Colors.PrimaryText
end

function UITheme.GetRoleColor(role: string): Color3
	return (UITheme.RoleColors :: any)[role] or UITheme.Colors.NeutralSilver
end

function UITheme.GetPhaseColor(phase: string): Color3
	return (UITheme.PhaseColors :: any)[phase] or UITheme.Colors.SecondaryText
end

function UITheme.GetRarityColor(rarity: string): Color3
	return (UITheme.RarityColors :: any)[rarity] or UITheme.Colors.NeutralSilver
end

function UITheme.WithAlpha(color: Color3, alpha: number): Color3
	return color:Lerp(Color3.new(0, 0, 0), 1 - math.clamp(alpha, 0, 1))
end

function UITheme.LerpColor(a: Color3, b: Color3, t: number): Color3
	return a:Lerp(b, math.clamp(t, 0, 1))
end

function UITheme.IsTouchDevice(): boolean
	local UserInputService = game:GetService("UserInputService")
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function UITheme.IsMobileViewport(viewportSize: Vector2): boolean
	return viewportSize.X < 700 or viewportSize.Y < 500
end

function UITheme.Clamp01(v: number): number
	return math.clamp(v, 0, 1)
end

function UITheme.FormatNumber(n: number): string
	if n >= 1000000 then
		return string.format("%.1fM", n / 1000000)
	elseif n >= 1000 then
		return string.format("%.1fK", n / 1000)
	end
	return tostring(math.floor(n))
end

function UITheme.FormatTime(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	local mins = math.floor(s / 60)
	local rem = s % 60
	if mins > 0 then
		return string.format("%d:%02d", mins, rem)
	end
	return string.format("%02d", rem)
end

function UITheme.FormatPercent(v: number): string
	return string.format("%.1f%%", v)
end

return UITheme
