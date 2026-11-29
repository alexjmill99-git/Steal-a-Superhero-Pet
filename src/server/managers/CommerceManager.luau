--!strict
-- Robux shortcuts and gifts: prompts, receipts and the gift inbox.
--
-- A client asks for a purchase through CommerceNet.Request with { kind, key?, gift? }. The server quotes
-- the grant against the recipient's live profile, picks the developer product for the current price band
-- (Shared.Products), persists any gift recipient on the buyer's profile and prompts the purchase.
-- ProcessReceipt grants once per PurchaseId through PetRoleManager.ApplyPurchase and only then reports
-- PurchaseGranted. A gift whose recipient has left goes to their inbox and lands on their next join.
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Products = require(ReplicatedStorage.Shared.Products)
local Roles = require(script.Parent.PetRoleManager)
local Feedback = require(script.Parent.FeedbackReceipts)

local Commerce = {}

type Grant = { kind: string, key: string? }
type GiftEntry = { id: string, grant: Grant, from: string }

local GIFTABLE = { trail = true, aura = true, potion = true }
local KINDS = { lift = true, upgrade = true, trail = true, aura = true, potion = true, rebirthSkip = true }
local PROMPT_GAP = 1 -- proposal: one prompt per second per player
local READY_WAIT = 10 -- seconds a receipt waits for the buyer's profile before retrying later

local specs: { [number]: Grant } = {}
local lastPrompt: { [Player]: number } = {}
local drained: { [Player]: boolean } = {}
local inboxStore: DataStore? = nil
local memoryInbox: { [string]: { GiftEntry } } = {}
local requestRemote: RemoteFunction

local function index(kind: string, key: string?, id: any)
	if type(id) == "number" and id > 0 then
		specs[id] = { kind = kind, key = key }
	end
end

local function buildIndex()
	for _, id in Products.Lift do
		index("lift", nil, id)
	end
	for key, bands in Products.Upgrade do
		for _, id in bands do
			index("upgrade", key, id)
		end
	end
	for key, id in Products.Trail do
		index("trail", key, id)
	end
	for key, id in Products.Aura do
		index("aura", key, id)
	end
	for key, id in Products.Potion do
		index("potion", key, id)
	end
	for _, id in Products.RebirthSkip do
		index("rebirthSkip", nil, id)
	end
end

local function productFor(grant: Grant, price: number?): number?
	local kind, key = grant.kind, grant.key
	if kind == "lift" then
		return price and Products.Lift[price]
	elseif kind == "upgrade" then
		local bands = key and (Products.Upgrade :: any)[key]
		return bands and price and bands[price]
	elseif kind == "trail" then
		return key and Products.Trail[key]
	elseif kind == "aura" then
		return key and Products.Aura[key]
	elseif kind == "potion" then
		return key and Products.Potion[key]
	elseif kind == "rebirthSkip" then
		return price and Products.RebirthSkip[price]
	end
	return nil
end

local function notice(player: Player, text: string, tone: string)
	Feedback.Emit(player, "Notice", nil, { tone = tone, code = "Purchase", text = text })
end

-- ── Gift inbox ──────────────────────────────────────────────────────────────────────────────────

local function updateInbox(userId: number, transform: ({ GiftEntry }) -> { GiftEntry }): boolean
	local key = tostring(userId)
	if inboxStore then
		local store = inboxStore :: DataStore
		local ok = pcall(function()
			store:UpdateAsync(key, function(old)
				return transform(if type(old) == "table" then old else {})
			end)
		end)
		return ok
	end
	memoryInbox[key] = transform(memoryInbox[key] or {})
	return true
end

local function pushGift(userId: number, entry: GiftEntry): boolean
	return updateInbox(userId, function(list)
		for _, existing in list do
			if existing.id == entry.id then
				return list
			end
		end
		table.insert(list, entry)
		return list
	end)
end

local function readInbox(userId: number): { GiftEntry }
	local key = tostring(userId)
	if inboxStore then
		local store = inboxStore :: DataStore
		local ok, value = pcall(function()
			return store:GetAsync(key)
		end)
		return if ok and type(value) == "table" then value else {}
	end
	return table.clone(memoryInbox[key] or {})
end

local function drainInbox(player: Player)
	if drained[player] then
		return
	end
	local ledger = Roles.Ledger(player)
	if not ledger or not ledger.ready then
		return
	end
	drained[player] = true
	local delivered: { [string]: boolean } = {}
	for _, entry in readInbox(player.UserId) do
		if type(entry) == "table" and type(entry.id) == "string" and type(entry.grant) == "table" then
			if Roles.ApplyPurchase(player, "gift:" .. entry.id, entry.grant, entry.from) then
				delivered[entry.id] = true
			end
		end
	end
	if next(delivered) then
		updateInbox(player.UserId, function(list)
			local kept = {}
			for _, entry in list do
				if not delivered[entry.id] then
					table.insert(kept, entry)
				end
			end
			return kept
		end)
	end
end

-- ── Purchase requests ───────────────────────────────────────────────────────────────────────────

local function onRequest(player: Player, request: any)
	if typeof(request) ~= "table" or type(request.kind) ~= "string" or not KINDS[request.kind] then
		return { ok = false, message = "Invalid purchase" }
	end
	local key = request.key
	if key ~= nil and type(key) ~= "string" then
		return { ok = false, message = "Invalid purchase" }
	end
	local now = os.clock()
	if now - (lastPrompt[player] or -math.huge) < PROMPT_GAP then
		return { ok = false, message = "One purchase at a time" }
	end
	local grant: Grant = { kind = request.kind, key = key }
	local recipient = player
	local giftUserId: number? = nil
	if request.gift ~= nil then
		if type(request.gift) ~= "number" or not GIFTABLE[grant.kind] then
			return { ok = false, message = "This item can't be gifted" }
		end
		local target = Players:GetPlayerByUserId(request.gift)
		if not target or target == player then
			return { ok = false, message = "Choose another player in this server" }
		end
		recipient, giftUserId = target, target.UserId
	end
	local ok, message, price = Roles.QuoteGrant(recipient, grant)
	if not ok then
		local text = if giftUserId and message == "Already owned"
			then recipient.DisplayName .. " already owns this"
			else message or "Purchase unavailable"
		notice(player, text, "error")
		return { ok = false, message = text }
	end
	local productId = productFor(grant, price)
	if not productId then
		notice(player, "This Robux purchase isn't on sale", "error")
		return { ok = false, message = "This Robux purchase isn't on sale" }
	end
	-- Persist the recipient (or clear an earlier gift on this product) before the prompt opens.
	if (giftUserId or Roles.GiftIntent(player, productId)) and not Roles.SetGiftIntent(player, productId, giftUserId) then
		return { ok = false, message = "Saving could not be confirmed. Try again." }
	end
	lastPrompt[player] = now
	MarketplaceService:PromptProductPurchase(player, productId)
	return { ok = true, productId = productId }
end

-- ── Receipts ────────────────────────────────────────────────────────────────────────────────────

local function waitForProfile(player: Player): boolean
	local deadline = os.clock() + READY_WAIT
	while player.Parent == Players and os.clock() < deadline do
		local ledger = Roles.Ledger(player)
		if ledger and ledger.ready then
			return true
		end
		task.wait(0.25)
	end
	return false
end

local function processReceipt(receipt): Enum.ProductPurchaseDecision
	local spec = specs[receipt.ProductId]
	local buyer = Players:GetPlayerByUserId(receipt.PlayerId)
	if not spec or not buyer or not waitForProfile(buyer) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receipt.PurchaseId)
	if Roles.HasReceipt(buyer, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local grant: Grant = { kind = spec.kind, key = spec.key }
	local giftTo = Roles.GiftIntent(buyer, receipt.ProductId)
	if type(giftTo) == "number" and giftTo ~= buyer.UserId and GIFTABLE[spec.kind] then
		local target = Players:GetPlayerByUserId(giftTo)
		local delivered = target ~= nil and Roles.ApplyPurchase(target, "gift:" .. purchaseId, grant, buyer.DisplayName)
		if not delivered then
			delivered = pushGift(giftTo, { id = purchaseId, grant = grant, from = buyer.DisplayName })
		end
		if delivered and Roles.CloseGift(buyer, purchaseId, receipt.ProductId) then
			notice(buyer, "Gift sent to " .. (if target then target.DisplayName else "your friend"), "milestone")
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local saved = Roles.ApplyPurchase(buyer, purchaseId, grant)
	return if saved then Enum.ProductPurchaseDecision.PurchaseGranted else Enum.ProductPurchaseDecision.NotProcessedYet
end

function Commerce.Init()
	buildIndex()
	if not RunService:IsStudio() or workspace:GetAttribute("EchowingPersistInStudio") == true then
		inboxStore = DataStoreService:GetDataStore("SuperheroPetGifts_v1")
	end
	local folder = ReplicatedStorage:FindFirstChild("CommerceNet")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "CommerceNet"
		folder.Parent = ReplicatedStorage
	end
	local remote = folder:FindFirstChild("Request")
	if not remote then
		remote = Instance.new("RemoteFunction")
		remote.Name = "Request"
		remote.Parent = folder
	end
	requestRemote = remote :: RemoteFunction
end

function Commerce.Start()
	requestRemote.OnServerInvoke = onRequest
	MarketplaceService.ProcessReceipt = processReceipt
	Roles.ProfileChanged:Connect(function(player)
		if not drained[player] then
			task.spawn(drainInbox, player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastPrompt[player] = nil
		drained[player] = nil
	end)
end

-- Studio fixture: push a gift into a user's inbox without a receipt.
function Commerce.StudioGift(userId: number, entry: GiftEntry): boolean
	return RunService:IsStudio() and pushGift(userId, entry)
end

return Commerce
