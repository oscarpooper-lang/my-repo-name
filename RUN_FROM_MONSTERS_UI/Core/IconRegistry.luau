--!strict
--[[
	RUN FROM MONSTERS UI v2 — Core/IconRegistry.luau

	Maps UI icons to "Neon Cyber Arcade Icon Atlas.png" (1536x1024, 9x8 grid)
	using exact measured pixel valley rects so zero icons clip their glow.

	HOW TO ACTIVATE YOUR UPLOADED ATLAS:
	  1. Upload "Neon Cyber Arcade Icon Atlas.png" to Roblox Creator Hub / Studio Asset Manager.
	  2. Paste its rbxassetid into `IconRegistry.ATLAS_ASSET_ID` below.
	  3. Every `Status = "ATLAS"` icon immediately switches from fallback badge to the crisp PNG!

	GENRE PLACEHOLDERS (`Status = "PLACEHOLDER"`):
	  Concepts that do NOT have a genre-accurate icon in the atlas (e.g., Tail Whip,
	  Ground Stomp, Kaiju Roar, Runner Punch, Parkour Slide, Trails, City Building,
	  Map Vote, Spectate Cam) render a clean cyber-framed placeholder badge with a
	  `PH` corner tag. When you create custom art for any of them, drop its
	  `AssetId = "rbxassetid://..."` right into that entry below!
]]

local UITheme = require(script.Parent:WaitForChild("UITheme"))

export type IconSpec = {
	Status: "ATLAS" | "PLACEHOLDER",
	Code: string,           -- Short readable label used for placeholders & pre-upload fallback
	Accent: Color3,
	RectOffset: Vector2?,   -- Exact pixel offset in 1536x1024 atlas
	RectSize: Vector2?,     -- Exact pixel size in 1536x1024 atlas
	AssetId: string?,       -- Optional per-icon custom rbxassetid override
	RecommendedArt: string?,-- Art brief for missing / genre-mismatched icons
}

local IconRegistry = {}

-- Paste your uploaded "Neon Cyber Arcade Icon Atlas.png" asset ID here:
IconRegistry.ATLAS_ASSET_ID = "rbxassetid://0"

-- Exact valley-cut grid coordinates measured from Neon Cyber Arcade Icon Atlas.png (1536x1024)
local COL_CUTS = { 0, 182, 366, 534, 686, 856, 1014, 1174, 1358, 1536 }
local ROW_CUTS = { 0, 140, 276, 398, 532, 654, 772, 896, 1024 }

local function atlasCell(row0: number, col0: number, code: string, accent: Color3): IconSpec
	local x0 = COL_CUTS[col0 + 1]
	local x1 = COL_CUTS[col0 + 2]
	local y0 = ROW_CUTS[row0 + 1]
	local y1 = ROW_CUTS[row0 + 2]
	return {
		Status = "ATLAS",
		Code = code,
		Accent = accent,
		RectOffset = Vector2.new(x0, y0),
		RectSize = Vector2.new(x1 - x0, y1 - y0),
	}
end

local function placeholder(code: string, accent: Color3, recommendedArt: string, assetId: string?): IconSpec
	return {
		Status = if assetId and assetId ~= "" then "ATLAS" else "PLACEHOLDER",
		Code = code,
		Accent = accent,
		AssetId = assetId,
		RecommendedArt = recommendedArt,
	}
end

local C = UITheme.Colors

IconRegistry.Icons = {
	--// VERIFIED GENRE-MATCHING ICONS FROM NEON CYBER ARCADE ICON ATLAS -------
	Lobby         = atlasCell(0, 0, "HOME",  C.RunnerCyan),
	Locker        = atlasCell(0, 3, "LOCK",  C.Purple),
	Shop          = atlasCell(0, 4, "SHOP",  C.RunnerCyan),
	Crate         = atlasCell(0, 8, "BOX",   C.Gold),

	Wins          = atlasCell(1, 0, "WIN",   C.Gold),
	MonsterChance = atlasCell(1, 4, "KING",  C.Gold),
	Settings      = atlasCell(1, 6, "SET",   C.NeutralSilver),

	AlivePlayers  = atlasCell(2, 0, "RUN",   C.RunnerCyan),
	Leaderboard   = atlasCell(2, 3, "RANK",  C.Purple),
	Quests        = atlasCell(2, 5, "QST",   C.Gold),
	Badge         = atlasCell(2, 7, "BDG",   C.Gold),

	Coin          = atlasCell(3, 0, "COIN",  C.Gold),
	Gem           = atlasCell(3, 2, "GEM",   C.RunnerCyan),
	AddCoins      = atlasCell(3, 3, "+",     C.Gold),
	VIP           = atlasCell(3, 5, "VIP",   C.Gold),
	Ticket        = atlasCell(3, 7, "PASS",  C.RunnerCyan),
	DailyGift     = atlasCell(3, 8, "GIFT",  C.MonsterCrimson),

	Play          = atlasCell(4, 0, "PLAY",  C.SuccessGreen),
	Skip          = atlasCell(4, 1, "NEXT",  C.SuccessGreen),
	Refresh       = atlasCell(4, 4, "SYNC",  C.RunnerCyan),
	ExitLobby     = atlasCell(4, 6, "EXIT",  C.NeutralSilver),
	AudioOn       = atlasCell(4, 7, "SFX",   C.RunnerCyan),
	AudioMuted    = atlasCell(4, 8, "MUTE",  C.MonsterCrimson),

	DangerAlert   = atlasCell(5, 0, "WARN",  C.MonsterCrimson),
	Skull         = atlasCell(5, 1, "KO",    C.MonsterCrimson),
	Close         = atlasCell(5, 2, "X",     C.MonsterCrimson),
	Check         = atlasCell(5, 3, "OK",    C.SuccessGreen),
	Info          = atlasCell(5, 4, "INFO",  C.RunnerCyan),
	Help          = atlasCell(5, 5, "?",     C.RunnerCyan),
	HideHUD       = atlasCell(5, 8, "HIDE",  C.SecondaryText),

	Monster       = atlasCell(6, 0, "KAIJU", C.MonsterCrimson),
	MonsterActive = atlasCell(6, 1, "RAGE",  C.MonsterCrimson),
	Claw          = atlasCell(6, 2, "CLAW",  C.MonsterCrimson),
	Beam          = atlasCell(6, 4, "BEAM",  C.BeamBlue),
	Shield        = atlasCell(6, 5, "DEF",   C.RunnerCyan),
	Dash          = atlasCell(6, 6, "DASH",  C.Gold),
	Runner        = atlasCell(6, 7, "RUN",   C.RunnerCyan),
	Target        = atlasCell(6, 8, "LOCK",  C.MonsterCrimson),

	Portal        = atlasCell(7, 0, "RIFT",  C.Purple),
	BossCrown     = atlasCell(7, 1, "BOSS",  C.Purple),
	Star          = atlasCell(7, 2, "STAR",  C.Gold),
	Flame         = atlasCell(7, 4, "FIRE",  C.DangerOrange),
	Radiation     = atlasCell(7, 6, "RAD",   C.WarningAmber),
	KaijuWarning  = atlasCell(7, 8, "ALERT", C.WarningAmber),

	--// GENRE PLACEHOLDERS (missing or mismatched in atlas — drop AssetId when ready)
	TailWhip      = placeholder("TAIL",  C.MonsterCrimson, "Kaiju sweeping tail whip silhouette", nil),
	GroundStomp   = placeholder("STOMP", C.DangerOrange,   "Kaiju foot shockwave impact crater",  nil),
	KaijuRoar     = placeholder("ROAR",  C.MonsterCrimson, "Kaiju roaring sonic shockwave rings", nil),
	KaijuPose     = placeholder("POSE",  C.Purple,         "Kaiju victory / emote silhouette",    nil),
	RunnerPunch   = placeholder("PUNCH", C.RunnerCyan,     "Cyber-gauntlet kinetic fist impact",  nil),
	RunnerSlide   = placeholder("SLIDE", C.MomentumPink,   "Parkour low-slide motion silhouette", nil),
	RunnerTrail   = placeholder("TRAIL", C.MomentumPink,   "Neon parkour speed boots / ribbon",   nil),
	DodgeFX       = placeholder("DODGE", C.RunnerCyan,     "Phantom dash afterimage silhouette",  nil),
	SpectateCam   = placeholder("CAM",   C.NeutralSilver,  "Tokyo news drone / broadcast camera", nil),
	CityBuilding  = placeholder("CITY",  C.DangerOrange,   "Crumbling Tokyo neon skyscraper",     nil),
	MapVote       = placeholder("MAP",   C.RunnerCyan,     "Tokyo Tower skyline / map pin",       nil),
} :: { [string]: IconSpec }

function IconRegistry.Get(iconName: string): IconSpec
	return IconRegistry.Icons[iconName] or placeholder(string.sub(string.upper(iconName), 1, 5), C.SecondaryText, "Missing icon: " .. iconName, nil)
end

function IconRegistry.HasUploadedAtlas(): boolean
	return IconRegistry.ATLAS_ASSET_ID ~= "" and IconRegistry.ATLAS_ASSET_ID ~= "rbxassetid://0"
end

-- Detached badge prototypes (one per icon): shop grids and hotbars Clone a
-- ~7-instance badge dozens of times, which is far cheaper than rebuilding it.
local _badgePrototypes: { [string]: Frame } = {}

local function buildBadge(iconName: string, spec: IconSpec, accent: Color3): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Icon_" .. iconName
	holder.BackgroundColor3 = if spec.Status == "PLACEHOLDER" then Color3.fromHex("#182034") else Color3.fromHex("#0E1526")
	holder.BackgroundTransparency = 0.08
	holder.BorderSizePixel = 0

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 7)
	corner.Parent = holder

	local stroke = Instance.new("UIStroke")
	stroke.Name = "IconStroke"
	stroke.Color = accent
	stroke.Thickness = if spec.Status == "PLACEHOLDER" then 1.5 else 1.2
	stroke.Transparency = if spec.Status == "PLACEHOLDER" then 0.2 else 0.45
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = holder

	local codeLabel = Instance.new("TextLabel")
	codeLabel.Name = "Code"
	codeLabel.Size = UDim2.fromScale(1, 1)
	codeLabel.BackgroundTransparency = 1
	codeLabel.Font = UITheme.Fonts.DisplayBold
	codeLabel.Text = spec.Code
	codeLabel.TextColor3 = accent
	codeLabel.TextScaled = true
	codeLabel.Parent = holder

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 3)
	pad.PaddingRight = UDim.new(0, 3)
	pad.PaddingTop = UDim.new(0, 3)
	pad.PaddingBottom = UDim.new(0, 3)
	pad.Parent = codeLabel

	if spec.Status == "PLACEHOLDER" then
		-- Subtle corner tag so devs can instantly spot genre-placeholder slots
		local tag = Instance.new("TextLabel")
		tag.Name = "PlaceholderTag"
		tag.AnchorPoint = Vector2.new(1, 0)
		tag.Position = UDim2.new(1, -1, 0, 1)
		tag.Size = UDim2.fromOffset(14, 9)
		tag.BackgroundColor3 = accent
		tag.BackgroundTransparency = 0.15
		tag.BorderSizePixel = 0
		tag.Font = UITheme.Fonts.Mono
		tag.Text = "PH"
		tag.TextSize = 7
		tag.TextColor3 = UITheme.Colors.Background
		tag.Parent = holder
		local tc = Instance.new("UICorner")
		tc.CornerRadius = UDim.new(0, 3)
		tc.Parent = tag
	end

	return holder
end

function IconRegistry.Create(iconName: string, size: UDim2, overrideAccent: Color3?, compactBadge: boolean?): Frame
	local spec = IconRegistry.Get(iconName)
	local accent = overrideAccent or spec.Accent

	-- Case 3 first (most common pre-upload path): clone the cached badge
	-- prototype instead of rebuilding ~7 instances per icon.
	local wantsSprite = (spec.AssetId and spec.AssetId ~= "" and spec.AssetId ~= "rbxassetid://0")
		or (spec.Status == "ATLAS" and spec.RectOffset and spec.RectSize and IconRegistry.HasUploadedAtlas())
	if not wantsSprite then
		local proto = _badgePrototypes[iconName]
		if not proto then
			proto = buildBadge(iconName, spec, spec.Accent)
			_badgePrototypes[iconName] = proto
		end
		local badge = (proto :: Frame):Clone()
		badge.Name = "Icon_" .. iconName
		badge.Size = size
		badge.BackgroundTransparency = if compactBadge and spec.Status ~= "PLACEHOLDER" then 0.25 else 0.08
		if accent ~= spec.Accent then
			local stroke = badge:FindFirstChild("IconStroke")
			if stroke and stroke:IsA("UIStroke") then
				(stroke :: UIStroke).Color = accent
			end
			local codeLabel = badge:FindFirstChild("Code")
			if codeLabel and codeLabel:IsA("TextLabel") then
				(codeLabel :: TextLabel).TextColor3 = accent
			end
			local tag = badge:FindFirstChild("PlaceholderTag")
			if tag and tag:IsA("TextLabel") then
				(tag :: TextLabel).BackgroundColor3 = accent
			end
		end
		return badge
	end

	local holder = Instance.new("Frame")
	holder.Name = "Icon_" .. iconName
	holder.Size = size
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0

	-- Case 1: Custom single-icon AssetId provided (even on a previously placeholder entry)
	if spec.AssetId and spec.AssetId ~= "" and spec.AssetId ~= "rbxassetid://0" then
		local img = Instance.new("ImageLabel")
		img.Name = "Sprite"
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = spec.AssetId
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = holder
		return holder
	end

	-- Case 2: Atlas icon AND atlas has been uploaded
	if spec.Status == "ATLAS" and spec.RectOffset and spec.RectSize and IconRegistry.HasUploadedAtlas() then
		local img = Instance.new("ImageLabel")
		img.Name = "AtlasSprite"
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = IconRegistry.ATLAS_ASSET_ID
		img.ImageRectOffset = spec.RectOffset
		img.ImageRectSize = spec.RectSize
		img.ScaleType = Enum.ScaleType.Fit
		img.Parent = holder
		return holder
	end

	return holder
end

return IconRegistry
