--!strict
-- Earnings, the training lift, permanent upgrades, trails, auras and rebirth.
-- One module so the server charges and the boards, panels and HUD quote the same numbers.
-- Every tuned value carries its source: ref (read from footage), derived (computed from readings),
-- proposal (ours to choose) or owner. Recordings: Fresh = GameReferenceFresh.mp4, A =
-- BaseGameReference.mp4, B = GameReference2.mp4. Names are this game's own.
local Catalog = require(script.Parent.Pets.PackCatalog)
local Roster = require(script.Parent.Enemies.Roster)

local P = {}

P.StartingCash = 100 -- ref: Fresh 00:49, new profile HUD $100
P.BaseWalkSpeed = 30 -- ref: A 04:01 Trails header "Walk Speed: 30" before any trail

-- ── Training lift ───────────────────────────────────────────────────────────────────────────────

P.Station = {
	Interval = 0.25, -- proposal: build/01, four pulses per second (Fresh 00:56–01:02 reaches 120 Power in ~6 s at +5)
	MaxTier = 100, -- ref: Game 3 01:05, Level 100 MAX LEVEL
	Reach = 18, -- proposal: buy from the board or the lift deck (board stands 8.3 studs from the deck centre)
}

-- Cash for current tier → next. derived: round(250 × 1.26^(tier−1)) fits $250, $315, $397 (Fresh 03:17–03:21),
-- $20.2K–$40.4K at tiers 20–23 (B 00:07–00:13), $204K at 30 (Fresh 32:36) and $1.29M at 38 (Fresh 40:44).
function P.StationPrice(tier: number): number
	return math.round(250 * 1.26 ^ (tier - 1))
end

-- Robux shortcut shown on the board. ref: R$1 at tiers 1–2 (Fresh 01:01, 03:17), R$12 at 20, R$15 at 21–23 (B),
-- R$19 at 30, R$25 at 31–32, R$29 at 36–38 (Fresh 32:36, 33:06, 40:44). Between readings: proposal step.
local STATION_ROBUX: { { number } } = { { 1, 1 }, { 10, 5 }, { 20, 12 }, { 21, 15 }, { 30, 19 }, { 31, 25 }, { 36, 29 } }
P.StationRobuxBands = STATION_ROBUX
function P.StationRobux(tier: number): number
	local price = 1
	for _, step in STATION_ROBUX do
		if tier >= step[1] then
			price = step[2]
		end
	end
	return price
end

-- Owner: AFK training runs indefinitely, below ordinary combat in the
-- player's unlocked field. Proposal: neutral Power/s at lift 100, tuned
-- against successful field groups in tools/progression/world1_pacing.py.
-- The lower Cinder rate reflects longer fights. Neither streaks nor boss
-- payouts apply here. Rebirths retain the player's earned field access.
local FIELD_LIFT_RATES = {
	100, 180, 1200, 3600, 4000, 1.1e6, 3e9, 2.5e12, 2.75e15, 3e18,
}

function P.StationGain(tier: number, clears: { [string]: any }?): number
	local field = 1
	while clears and field < #FIELD_LIFT_RATES and clears[Roster.Zones[field].guardianId] do
		field += 1
	end
	-- Proposal: 20% to 100% with diminishing returns. Fresh 00:56 still
	-- earns 5 per pulse at tier 1. Boosts multiply this once, like kills.
	local rank = math.clamp(math.floor(tier), 1, P.Station.MaxTier)
	local progress = (math.sqrt(rank) - 1) / (math.sqrt(P.Station.MaxTier) - 1)
	return FIELD_LIFT_RATES[field] * (0.2 + 0.8 * progress) * P.Station.Interval
end

-- Plate stages on the lift. proposal: the authored Tier2/Tier3 plates appear at tiers 2 and 3.
P.StationPlateTiers = { 2, 3 }

-- ── Permanent upgrades (six rows, A 01:02–01:07 opening state) ─────────────────────────────────

export type Upgrade = {
	key: string,
	name: string,
	icon: string,
	cap: number,
	base: number,
	growth: number,
	freeFirst: boolean?,
	robux: number?,
}

P.Upgrades = {
	-- ref: A 01:02 ×1, 0/50, $1.5K, R$9. derived: ×1.6 per rank fits $165K at 10 and $1.73M at 15 (Fresh 32:18–32:22).
	{ key = "cash", name = "Cash multiplier", icon = "Cash", cap = 50, base = 1500, growth = 1.6, robux = 9 },
	-- ref: A 01:02 +0%, first FREE, then $775 (A 03:50). derived: ×1.55 fits $96.2K at rank 12 (Fresh 32:18).
	{ key = "health", name = "Max health", icon = "Health", cap = 50, base = 775, growth = 1.55, freeFirst = true },
	-- ref: A 01:02 5 packs, 0/10, $5K, R$19. derived: ×4 fits $20K at 1 and $5.12M at 5 (Fresh 30:46–31:02).
	{ key = "carry", name = "Carry capacity", icon = "Shop", cap = 10, base = 5000, growth = 4, robux = 19 },
	-- ref: A 01:02 10%, 0/50, $2K. derived: ×1.55 fits $596K at rank 13 (Fresh 32:24).
	{ key = "crit", name = "Critical chance", icon = "Jab", cap = 50, base = 2000, growth = 1.55 },
	-- ref: A 01:02 −0%, 0/50, $2.5K. derived: ×1.55 fits $481K at 12 and $745K at 13 (Fresh 32:24, 34:24).
	{ key = "cooldown", name = "Ability cooldown", icon = "Wave", cap = 50, base = 2500, growth = 1.55 },
	-- ref: A 01:02 5s, 0/50, $1K. derived: ×1.5 fits $38.4K at rank 9 (Fresh 32:24).
	{ key = "streak", name = "Streak time", icon = "Power", cap = 50, base = 1000, growth = 1.5 },
} :: { Upgrade }

P.UpgradeByKey = {} :: { [string]: Upgrade }
for _, row in P.Upgrades do
	P.UpgradeByKey[row.key] = row
end

-- Robux shortcut for rank → rank + 1 by rank band. ref: R$9 at rank 0 (Cash, A 01:02), R$15 at Crit 13 and
-- Cooldown 12, R$9 at Streak 9 (Fresh 32:24); Carry R$19 at 0 (A 01:02) and R$49 at 5 (Fresh 32:24).
-- proposal: the bands between and above those readings.
local UPGRADE_ROBUX: { { number } } = { { 0, 9 }, { 10, 15 }, { 20, 25 }, { 30, 39 }, { 40, 59 } }
local CARRY_ROBUX: { { number } } = { { 0, 19 }, { 2, 29 }, { 4, 49 }, { 6, 79 }, { 8, 99 } }
P.UpgradeRobuxBands = UPGRADE_ROBUX
P.CarryRobuxBands = CARRY_ROBUX
function P.UpgradeRobux(key: string, rank: number): number?
	local row = P.UpgradeByKey[key]
	if not row or rank >= row.cap or (row.freeFirst and rank == 0) then
		return nil
	end
	local price = nil
	for _, band in if key == "carry" then CARRY_ROBUX else UPGRADE_ROBUX do
		if rank >= band[1] then
			price = band[2]
		end
	end
	return price
end

-- Cash for rank → rank + 1, or nil at the cap. 0 means the free first rank.
function P.UpgradePrice(key: string, rank: number): number?
	local row = P.UpgradeByKey[key]
	if not row or rank >= row.cap then
		return nil
	end
	if row.freeFirst then
		return if rank == 0 then 0 else math.round(row.base * row.growth ^ (rank - 1))
	end
	return math.round(row.base * row.growth ^ rank)
end

-- ref: Fresh 30:42–31:08 and 34:20–34:26 per-rank steps.
function P.CashRankMultiplier(rank: number): number
	return 1 + 0.1 * rank -- ref: +0.1× per rank (×2 at 10, ×2.5 at 15)
end
function P.HealthRankMultiplier(rank: number): number
	return 1 + 0.1 * rank -- ref: +10 percentage points per rank (A 03:50 +10%, Fresh 32:18 +120% at 12)
end
function P.CritChance(rank: number): number
	return 0.10 + 0.005 * rank -- ref: 10% base, +0.5 pp per rank (16% at 12, 16.5% at 13)
end
function P.CooldownMultiplier(rank: number): number
	return 1 - 0.005 * rank -- ref: −0.5% per rank (−6% at 12, −6.5% at 13)
end
function P.StreakSeconds(rank: number): number
	return 5 + 0.1 * rank -- ref: 5 s base, +0.1 s per rank (5.9 s at 9)
end
-- Owner P05: CommerceManager combines native and gifted ownership. Re-evaluate
-- policy at grant time. Never save the bonus in the purchased rank.
function P.HasDoubleBossLoot(player: Player): boolean
	return player:GetAttribute("DoubleBossLoot") == true and player:GetAttribute("PaidLuckEligible") == true
end

function P.CarryCapacity(rank: number, player: Player?): number
	local base = 5 + math.clamp(rank, 0, P.UpgradeByKey.carry.cap) -- ref: Fresh 30:46–31:02
	return base + (if player and P.HasDoubleBossLoot(player) then 1 else 0)
end

-- Displayed value of a row at a rank, in the row's own unit.
function P.UpgradeText(key: string, rank: number, player: Player?): string
	if key == "cash" then
		return string.format("×%g", P.CashRankMultiplier(rank))
	elseif key == "health" then
		return string.format("+%d%%", rank * 10)
	elseif key == "carry" then
		return string.format("%d packs", P.CarryCapacity(rank, player))
	elseif key == "crit" then
		return string.format("%g%%", P.CritChance(rank) * 100)
	elseif key == "cooldown" then
		return string.format("−%g%%", rank * 0.5)
	elseif key == "streak" then
		return string.format("%gs", P.StreakSeconds(rank))
	end
	return tostring(rank)
end

-- ── Trails and auras (fourteen each) ────────────────────────────────────────────────────────────

export type Gear = {
	id: string,
	name: string,
	rarity: string,
	price: number,
	robux: number?,
	speed: number?,
	multiplier: number?,
	colors: { Color3 },
	source: string,
}

local hex = Color3.fromHex

-- Rows 1–7: ref A 04:01–04:03, 07:45–07:46 and Fresh 34:00 (+8 free, +15 $3K, +22 $15K, +30 $60K, +40 $240K,
-- +50 $1M, +62 $4M). Fresh 34:00.5 and 34:02 show +75/$17M and +100.
-- T09 keeps its earned route. T10's proposed +106 splits the gap to T11's +112.
-- Rows 8–14 retain the game's mapped Robux products. Unobserved rows are proposals.
P.Trails = {
	{ id = "T01", name = "Chalk Ribbon", rarity = "Common", price = 0, speed = 8, colors = { hex("FFFFFF"), hex("B9D7F2") }, source = "ref" },
	{ id = "T02", name = "Fern Ribbon", rarity = "Uncommon", price = 3_000, robux = 12, speed = 15, colors = { hex("7BE36A"), hex("1E9E4C") }, source = "ref" },
	{ id = "T03", name = "Tide Ribbon", rarity = "Rare", price = 15_000, robux = 19, speed = 22, colors = { hex("63D4FF"), hex("2457D6") }, source = "ref" },
	{ id = "T04", name = "Taffy Ribbon", rarity = "Rare", price = 60_000, robux = 25, speed = 30, colors = { hex("FF9BD2"), hex("D2438C") }, source = "ref" },
	{ id = "T05", name = "Glacier Ribbon", rarity = "Epic", price = 240_000, robux = 39, speed = 40, colors = { hex("D8FBFF"), hex("38B8D8") }, source = "ref" },
	{ id = "T06", name = "Venom Ribbon", rarity = "Epic", price = 1_000_000, robux = 55, speed = 50, colors = { hex("D9FF3D"), hex("3E9E1A") }, source = "ref" },
	{ id = "T07", name = "Dusk Ribbon", rarity = "Legendary", price = 4_000_000, robux = 69, speed = 62, colors = { hex("FFC35A"), hex("E2366B") }, source = "ref" },
	{ id = "T08", name = "Cinder Ribbon", rarity = "Legendary", price = 17_000_000, robux = 89, speed = 75, colors = { hex("FFE07A"), hex("D9361E") }, source = "ref stat and cash / project Robux" },
	{ id = "T09", name = "Nebula Ribbon", rarity = "Mythic", price = 64_000_000, robux = 109, speed = 100, colors = { hex("C7A2FF"), hex("4B2AA8") }, source = "ref stat / project price" },
	{ id = "T10", name = "Aurora Ribbon", rarity = "Mythic", price = 256_000_000, robux = 139, speed = 106, colors = { hex("8CFFC9"), hex("7A4DFF") }, source = "proposal" },
	{ id = "T11", name = "Solar Ribbon", rarity = "God", price = 1_000_000_000, robux = 179, speed = 112, colors = { hex("FFF6B0"), hex("FF9A1F") }, source = "proposal" },
	{ id = "T12", name = "Comet Ribbon", rarity = "God", price = 4_000_000_000, robux = 229, speed = 124, colors = { hex("FFFFFF"), hex("5FA8FF") }, source = "proposal" },
	{ id = "T13", name = "Rift Ribbon", rarity = "Secret", price = 16_000_000_000, robux = 279, speed = 136, colors = { hex("2EF2E0"), hex("15283B") }, source = "proposal" },
	{ id = "T14", name = "Genesis Ribbon", rarity = "Cosmic", price = 64_000_000_000, robux = 349, speed = 150, colors = { hex("FF7AF0"), hex("31CBCA") }, source = "proposal" },
} :: { Gear }

-- Rows 1–7: ref A 04:09–04:11 and Fresh 33:55 (×1.5 free, ×2 $9K, ×3 $45K, ×4 $180K, ×5 $820K, ×7 $3.4M,
-- ×10 $17M). Fresh 30:16 shows the eighth aura at ×16. Its cash route and Robux product are
-- the game's existing offers. Rows 9–14 are proposals.
P.Auras = {
	{ id = "A01", name = "Spark Orbit", rarity = "Common", price = 0, multiplier = 1.5, colors = { hex("FFF3A6"), hex("F5C451") }, source = "ref" },
	{ id = "A02", name = "Gust Orbit", rarity = "Uncommon", price = 9_000, robux = 19, multiplier = 2, colors = { hex("FFFFFF"), hex("A9C7DE") }, source = "ref" },
	{ id = "A03", name = "Rime Orbit", rarity = "Rare", price = 45_000, robux = 29, multiplier = 3, colors = { hex("CFF5FF"), hex("4FA8E8") }, source = "ref" },
	{ id = "A04", name = "Jade Orbit", rarity = "Rare", price = 180_000, robux = 45, multiplier = 4, colors = { hex("9DFFB8"), hex("18A652") }, source = "ref" },
	{ id = "A05", name = "Volt Orbit", rarity = "Epic", price = 820_000, robux = 69, multiplier = 5, colors = { hex("FFFDE0"), hex("F2D031") }, source = "ref" },
	{ id = "A06", name = "Gilt Orbit", rarity = "Legendary", price = 3_400_000, robux = 109, multiplier = 7, colors = { hex("FFE58A"), hex("D49A1C") }, source = "ref" },
	{ id = "A07", name = "Cinder Orbit", rarity = "Legendary", price = 17_000_000, robux = 139, multiplier = 10, colors = { hex("FFB347"), hex("D2301E") }, source = "ref" },
	{ id = "A08", name = "Tidal Orbit", rarity = "Mythic", price = 85_000_000, robux = 179, multiplier = 16, colors = { hex("7FF0FF"), hex("1D5FCF") }, source = "ref stat / project price" },
	{ id = "A09", name = "Void Orbit", rarity = "Mythic", price = 425_000_000, robux = 229, multiplier = 20, colors = { hex("B78CFF"), hex("2A1450") }, source = "proposal" },
	{ id = "A10", name = "Prism Orbit", rarity = "God", price = 2_100_000_000, robux = 279, multiplier = 28, colors = { hex("FFFFFF"), hex("FF7AF0") }, source = "proposal" },
	{ id = "A11", name = "Solar Orbit", rarity = "God", price = 10_500_000_000, robux = 349, multiplier = 40, colors = { hex("FFF6B0"), hex("FF7A1F") }, source = "proposal" },
	{ id = "A12", name = "Nebula Orbit", rarity = "Secret", price = 52_000_000_000, robux = 449, multiplier = 55, colors = { hex("E3B8FF"), hex("6A2BD8") }, source = "proposal" },
	{ id = "A13", name = "Eclipse Orbit", rarity = "Secret", price = 260_000_000_000, robux = 549, multiplier = 75, colors = { hex("FFD36B"), hex("171A2E") }, source = "proposal" },
	{ id = "A14", name = "Genesis Orbit", rarity = "Cosmic", price = 1_300_000_000_000, robux = 699, multiplier = 100, colors = { hex("FF9CF5"), hex("31CBCA") }, source = "proposal" },
} :: { Gear }

P.TrailById = {} :: { [string]: Gear }
for _, row in P.Trails do
	P.TrailById[row.id] = row
end
P.AuraById = {} :: { [string]: Gear }
for _, row in P.Auras do
	P.AuraById[row.id] = row
end

-- ── Potions (Supply counter) ────────────────────────────────────────────────────────────────────

export type Potion = {
	id: string,
	name: string,
	effect: string,
	price: number,
	robux: number,
	multiplier: number,
	seconds: number,
	stock: number,
	colors: { Color3 },
}

-- ref: Fresh 17:31–17:45, Luck, Power and Health Potion I: $10K or R$19 each, three in stock per slot,
-- ×1.5 for 5:00. Using another adds five minutes to the running timer (Fresh 24:49–24:56).
P.Potions = {
	{ id = "luck", name = "Luck Tonic", effect = "Luck", price = 10_000, robux = 19, multiplier = 1.5, seconds = 300, stock = 3, colors = { hex("9DFF8A"), hex("1E9E4C") } },
	{ id = "power", name = "Power Tonic", effect = "Power", price = 10_000, robux = 19, multiplier = 1.5, seconds = 300, stock = 3, colors = { hex("D7B8FF"), hex("6A2BD8") } },
	{ id = "health", name = "Vital Tonic", effect = "Health", price = 10_000, robux = 19, multiplier = 1.5, seconds = 300, stock = 3, colors = { hex("FF9AAE"), hex("D2304E") } },
} :: { Potion }
P.PotionById = {} :: { [string]: Potion }
for _, row in P.Potions do
	P.PotionById[row.id] = row
end
-- proposal: a slot refills to three, 30 minutes after the first sale of its cycle (Fresh 17:34 shows 0/3 with
-- a 12:27 restock countdown).
P.PotionRestockSeconds = 1800

export type PotionState = {
	stock: { [string]: number },
	restockAt: { [string]: number },
	items: { [string]: number },
	active: { [string]: number },
}

-- Remaining stock at server time now (seconds), applying a due restock.
function P.PotionStock(potions: PotionState?, id: string, now: number): number
	local row = P.PotionById[id]
	if not row then
		return 0
	end
	local stock = potions and potions.stock[id]
	if stock == nil then
		return row.stock
	end
	local due = potions and potions.restockAt[id]
	if due and now >= due then
		return row.stock
	end
	return stock
end

function P.PotionFactor(potions: PotionState?, id: string, now: number): number
	local row = P.PotionById[id]
	local untilTime = potions and potions.active[id]
	return if row and untilTime and untilTime > now then row.multiplier else 1
end

-- ── Rebirth ─────────────────────────────────────────────────────────────────────────────────────

-- ref: Fresh 31:19–33:42, required levels 10, 20, 30, 40, 50, 75, 100, 150 for rebirths 1–8.
-- proposal: +50 levels for each later rebirth.
local REBIRTH_LEVELS = { 10, 20, 30, 40, 50, 75, 100, 150 }
function P.RebirthLevel(done: number): number
	return REBIRTH_LEVELS[done + 1] or (150 + 50 * (done + 1 - #REBIRTH_LEVELS))
end
-- ref: ×1.5, ×2 … ×5 total Cash and Power after rebirths 1–8. proposal: +0.5 per later rebirth.
function P.RebirthMultiplier(done: number): number
	return 1 + 0.5 * done
end
-- ref: Fresh R$15, 15, 25, 25, 39, 39, 59, 59 skip buttons for rebirths 1–8. proposal: R$59 after.
P.RebirthSkipRobux = { 15, 15, 25, 25, 39, 39, 59, 59 }
function P.RebirthSkipPrice(done: number): number
	return P.RebirthSkipRobux[done + 1] or 59
end

-- ── Player health ───────────────────────────────────────────────────────────────────────────────

-- Levels 1–38: ref/derived from Fresh and A; 366 at L19 before health rank and aura.
-- At 32:22 Fresh bought +130% health. Divide the rounded HUD readings by rank × aura
-- and, before 32:40, by the active ×1.5 tonic. This estimates neutral HP within the
-- display's precision. At L87 the ×5 → ×7 swap also yields 67.5K → 94.5K at fixed Power.
local voltHealthFactor = 2.3 * 5
local giltHealthFactor = 2.3 * 7
local HEALTH_ANCHORS = {
	{ 1, 100 }, { 2, 112 }, { 3, 124 }, { 4, 136 }, { 7, 175 }, { 10, 217 }, { 16, 313 }, { 17, 330 },
	{ 18, 348 }, { 19, 366 }, { 23, 444 }, { 27, 530 }, { 29, 576 }, { 30, 601 }, { 35, 728 }, { 36, 758 },
	{ 37, 788 }, { 38, 812 },
	{ 60, 43_000 / (voltHealthFactor * 1.5) }, -- Fresh 32:28
	{ 69, 55_500 / (voltHealthFactor * 1.5) }, -- 32:36
	{ 75, 43_600 / voltHealthFactor }, -- 32:42, tonic expired
	{ 87, 94_500 / giltHealthFactor }, { 92, 107_000 / giltHealthFactor }, -- 33:57.9, 34:09
	{ 99, 127_000 / giltHealthFactor }, { 102, 137_000 / giltHealthFactor }, -- 34:16, 35:30
	{ 130, 260_000 / giltHealthFactor }, { 141, 330_000 / giltHealthFactor }, -- 36:54, 37:42
	{ 148, 383_000 / giltHealthFactor }, { 165, 547_000 / giltHealthFactor }, -- 38:02, 40:44
}
function P.NeutralHealth(level: number): number
	level = math.max(1, level)
	for i = 2, #HEALTH_ANCHORS do
		local a, b = HEALTH_ANCHORS[i - 1], HEALTH_ANCHORS[i]
		if level <= b[1] or i == #HEALTH_ANCHORS then
			-- Proposal: linear between samples; continue the last measured slope above L165.
			return a[2] + (b[2] - a[2]) * (level - a[1]) / (b[1] - a[1])
		end
	end
	return 100
end

-- ── Combined multipliers ────────────────────────────────────────────────────────────────────────

-- Works on a saved profile and on the client snapshot (same field names).
export type Economy = {
	boost_power: (boolean | number)?,
	boost_cash: (boolean | number)?,
	upgrades: { [string]: number }?,
	capacityRanks: number?,
	rebirths: number?,
	trails: { owned: { [string]: boolean }, equipped: string? }?,
	auras: { owned: { [string]: boolean }, equipped: string? }?,
	claimed: { [string]: boolean }?,
	potions: PotionState?,
}

function P.Rank(state: Economy, key: string): number
	if key == "carry" then
		return state.capacityRanks or 0
	end
	return (state.upgrades or {})[key] or 0
end

function P.EquippedTrail(state: Economy): Gear?
	local id = state.trails and state.trails.equipped
	return if id then P.TrailById[id] else nil
end

function P.EquippedAura(state: Economy): Gear?
	local id = state.auras and state.auras.equipped
	return if id then P.AuraById[id] else nil
end

function P.AuraMultiplier(state: Economy): number
	local aura = P.EquippedAura(state)
	return if aura then aura.multiplier or 1 else 1
end

-- Index rows: derived from Fresh 09:54.5 (+5% Cash & Power after the Common claim); the bonus is additive.
function P.IndexMultiplier(state: Economy): number
	return 1 + Catalog.Bonus(state.claimed) / 100
end

-- Existing profiles use true for Double Power/Cash. New receipts store the
-- absolute tier, never the product of all preceding purchases (Fresh 07:38).
function P.BoostFactor(value: (boolean | number)?): number
	return if value == true then 2 elseif type(value) == "number" then value else 1
end

-- proposal (production/08 factor buckets): each bucket multiplies; round once at the end.
function P.CashMultiplier(state: Economy): number
	return P.BoostFactor(state.boost_cash) * P.CashRankMultiplier(P.Rank(state, "cash")) * P.RebirthMultiplier(state.rebirths or 0) * P.IndexMultiplier(state)
end

-- ref: aura multiplies bench pulses and boss Power (Fresh 15:41 vs 18:58, 33:55–34:06), and so does an
-- active Power potion (×1.5, the same fixture). now is server time in seconds; omitted means no potion.
function P.PowerMultiplier(state: Economy, now: number?): number
	local potion = if now then P.PotionFactor(state.potions, "power", now) else 1
	return P.BoostFactor(state.boost_power) * P.AuraMultiplier(state) * P.RebirthMultiplier(state.rebirths or 0) * P.IndexMultiplier(state) * potion
end

-- derived: Fresh 03:23–03:45, L19 366 → 403 (+10%) → 604 (×1.5), rounding once from unrounded factors.
-- ref: an active Health potion multiplies the result by 1.5 (Fresh 24:10, Lightning 14.2K → 17.7K with it running).
function P.MaxHealth(state: Economy, level: number, now: number?): number
	local potion = if now then P.PotionFactor(state.potions, "health", now) else 1
	return math.round(
		P.NeutralHealth(level) * P.HealthRankMultiplier(P.Rank(state, "health")) * P.AuraMultiplier(state) * potion
	)
end

-- ref: A 04:01, the equipped trail's bonus replaces the previous one (White 38, Lime 45).
function P.WalkSpeed(state: Economy): number
	local trail = P.EquippedTrail(state)
	return P.BaseWalkSpeed + (if trail then trail.speed or 0 else 0)
end

-- One suffix per power of 1,000 through the largest finite number.
local suffixes = { "K", "M", "B", "T", "Qa", "Qn", "Sx", "Sp", "Oc", "No", "Dc" }
local firstPair = #suffixes + 1
for tier = firstPair, 102 do
	local index = tier - firstPair
	suffixes[tier] = string.char(97 + math.floor(index / 26), 97 + index % 26)
end

function P.Short(n: number): string
	if n < 1000 then
		return tostring(math.floor(n))
	end
	if not (n < math.huge) then
		return tostring(n)
	end
	local tier = math.clamp(math.floor(math.log10(n) / 3), 1, #suffixes)
	local scaled = n / 10 ^ (3 * tier)
	local digits = string.format("%.2f", scaled)
	if digits == "1000.00" then
		return "1" .. suffixes[tier + 1]
	end
	return digits:gsub("0+$", ""):gsub("%.$", "") .. suffixes[tier]
end

return P
