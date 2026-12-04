--!strict
--[[
	RUN FROM MONSTERS UI — Controllers/MarketplaceController.luau
	Hardened GamePass & DeveloperProduct purchase controller:
	  - Pending-transaction locks per (kind, id) with safety timeout (prevents double-charges & silent freezes)
	  - Cached MarketplaceService:GetProductInfo live Robux price labels
	  - Purchase-finished listener emitting success/failure toast feedback via UIStore
	  - 100% preview-isolated & compatible with tests/run_marketplace_test.py
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local Root = script.Parent.Parent
local GameBridge = require(Root:WaitForChild("GameBridge"))

-- Optional UIStore lookup (stays safe in standalone unit test harnesses)
local UIStore: any = nil
pcall(function()
	local core = Root:FindFirstChild("Core")
	if core then
		local mod = core:FindFirstChild("UIStore")
		if mod then
			UIStore = require(mod :: any)
		end
	end
end)

export type ProductKind = "GamePass" | "DeveloperProduct"

export type CachedProductInfo = {
	Name: string,
	PriceInRobux: number?,
	FormattedPrice: string,
	FetchedAt: number,
}

local MarketplaceController = {}

local LOCK_TIMEOUT_SEC = 18
local INFO_CACHE_TTL_SEC = 300

local _pendingLocks: { [string]: number } = {}
local _infoCache: { [string]: CachedProductInfo } = {}
local _initialized = false
local _conns: { RBXScriptConnection } = {}

local function lockKey(kind: string, id: number): string
	return kind .. ":" .. tostring(id)
end

local function emitToast(text: string, tone: string)
	if UIStore and type(UIStore.EmitEvent) == "function" then
		UIStore.EmitEvent("Toast", { Text = text, Tone = tone })
	end
end

local function clearLock(kind: string, id: number)
	_pendingLocks[lockKey(kind, id)] = nil
end

function MarketplaceController.Init()
	if _initialized then return end
	_initialized = true
	pcall(function()
		if MarketplaceService.PromptGamePassPurchaseFinished then
			table.insert(_conns, MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player: Player, passId: number, purchased: boolean)
				if player ~= Players.LocalPlayer then return end
				clearLock("GamePass", passId)
				if purchased then
					emitToast("GamePass unlocked! Thank you!", "Success")
				else
					emitToast("GamePass purchase canceled.", "Muted")
				end
			end))
		end
		if MarketplaceService.PromptProductPurchaseFinished then
			table.insert(_conns, MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId: number, productId: number, purchased: boolean)
				local lp = Players.LocalPlayer
				if not lp or userId ~= lp.UserId then return end
				clearLock("DeveloperProduct", productId)
				if purchased then
					emitToast("Purchase complete! Rewards incoming.", "Success")
				else
					emitToast("Purchase canceled.", "Muted")
				end
			end))
		end
	end)
end

function MarketplaceController.IsPending(kind: string, id: number): boolean
	local key = lockKey(kind, id)
	local startedAt = _pendingLocks[key]
	if not startedAt then return false end
	if (os.clock() - startedAt) > LOCK_TIMEOUT_SEC then
		_pendingLocks[key] = nil
		return false
	end
	return true
end

function MarketplaceController.GetProductInfoCached(kind: ProductKind, id: number): CachedProductInfo?
	if type(id) ~= "number" or id <= 0 or id ~= math.floor(id) then
		return nil
	end
	local key = lockKey(kind, id)
	local cached = _infoCache[key]
	if cached and (os.clock() - cached.FetchedAt) < INFO_CACHE_TTL_SEC then
		return cached
	end
	local infoType = if kind == "GamePass" then Enum.InfoType.GamePass else Enum.InfoType.Product
	local ok, raw = pcall(function()
		return MarketplaceService:GetProductInfo(id, infoType)
	end)
	if not ok or type(raw) ~= "table" then
		return cached
	end
	local price = tonumber(raw.PriceInRobux)
	local entry: CachedProductInfo = {
		Name = tostring(raw.Name or "Item"),
		PriceInRobux = price,
		FormattedPrice = if price then ("R$ " .. tostring(math.floor(price))) else "OFFSALE",
		FetchedAt = os.clock(),
	}
	_infoCache[key] = entry
	return entry
end

function MarketplaceController.GetFormattedPrice(kind: ProductKind, id: number, fallbackLabel: string?): string
	if GameBridge.IsPreview then
		return fallbackLabel or "R$ —"
	end
	local info = MarketplaceController.GetProductInfoCached(kind, id)
	if info then
		return info.FormattedPrice
	end
	return fallbackLabel or "UNLOCK"
end

function MarketplaceController.Prompt(kind: any, id: any): (boolean, string)
	if GameBridge.IsPreview then
		return false, "Marketplace prompts are disabled in preview."
	end
	if kind ~= "GamePass" and kind ~= "DeveloperProduct" then
		return false, "Unsupported product kind."
	end
	if type(id) ~= "number" or id <= 0 or id ~= math.floor(id) then
		return false, "Product ID not configured yet."
	end
	if MarketplaceController.IsPending(kind, id) then
		emitToast("Purchase already in progress…", "Warning")
		return false, "Purchase already in progress."
	end
	local player = Players.LocalPlayer
	if not player then return false, "Player unavailable." end

	MarketplaceController.Init()
	local key = lockKey(kind, id)
	_pendingLocks[key] = os.clock()

	local ok, err = pcall(function()
		if kind == "GamePass" then
			MarketplaceService:PromptGamePassPurchase(player, id)
		else
			MarketplaceService:PromptProductPurchase(player, id)
		end
	end)
	if not ok then
		_pendingLocks[key] = nil
		emitToast("Purchase failed: " .. tostring(err), "Error")
		return false, "Prompt error: " .. tostring(err)
	end
	-- Release lock cleanly if Roblox prompt callback doesn't fire in unit-test mocks
	if not MarketplaceService.PromptGamePassPurchaseFinished then
		_pendingLocks[key] = nil
	end
	return true, "Purchase dialog opened."
end

function MarketplaceController.Destroy()
	for _, c in ipairs(_conns) do
		c:Disconnect()
	end
	table.clear(_conns)
	table.clear(_pendingLocks)
	_initialized = false
end

return MarketplaceController
