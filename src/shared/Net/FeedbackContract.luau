--!strict

-- Feedback receipt contract: reference-analysis/build/phases/15a-feedback-runtime.md.
-- The server has already applied a result when it emits its receipt; a receipt only tells the
-- player's client what to present. Transport: ReplicatedStorage.FeedbackNet.Receipt (RemoteEvent),
-- FireClient(player, receipt). Every receipt carries { kind, id, seq, at } plus its kind's fields.
--   id  = the committed result's own key (rewardId, bankId, lossId, request number) or a GUID
--   seq = per-player counter on this server
--   at  = workspace:GetServerTimeNow() at emit

local Contract = {}

Contract.Folder = "FeedbackNet"
Contract.Remote = "Receipt"

Contract.Kinds = table.freeze({
	KillReward = "KillReward",
	Level = "Level",
	TrainingTick = "TrainingTick",
	ChestReady = "ChestReady",
	ChestOpened = "ChestOpened",
	Banked = "Banked",
	HubPacksGranted = "HubPacksGranted",
	PurchaseGranted = "PurchaseGranted",
	Teleport = "Teleport",
	Death = "Death",
	GateOpened = "GateOpened",
	ZoneEntered = "ZoneEntered",
	Notice = "Notice",
	Placed = "Placed",
	Evolved = "Evolved",
	ShardChange = "ShardChange",
	-- Economy kinds (emitted by PetRoleManager after a committed RoleRequest, id econ:<token>:<seq>).
	Upgraded = "Upgraded",
	GearChanged = "GearChanged",
	Reborn = "Reborn",
})

-- P05. Ready and Opened describe the same settled award, even on overflow.
-- wrappers contains only new kept packs. haul includes prior cargo.
local chestFields = table.freeze({
	rewardId = "string",
	zoneKey = "string",
	origin = "Vector3?",
	award = "{ string }",
	wrappers = "{ string }",
	haul = "{ string }",
	replaced = "{ string }",
	excess = "number",
	doubled = "boolean",
	first = "boolean", -- first clear: the longer chest
	carried = "number",
	capacity = "number",
	cash = "number",
	power = "number",
})

-- Payload fields per kind as emitted (spec §2). Types are documentation; `?` may be nil.
Contract.Fields = table.freeze({
	-- EncounterRewards.CreditKill, credited and not a duplicate. streakEndsAt is server time.
	KillReward = table.freeze({
		enemyId = "string?",
		guardian = "boolean",
		origin = "Vector3?",
		cash = "number",
		power = "number",
		streak = "number",
		streakBonus = "number",
		streakEndsAt = "number?",
		cashTotal = "number",
		powerTotal = "number",
	}),
	-- PetRoleManager.CreditEncounter / updateTraining when playerLevel rises.
	Level = table.freeze({ from = "number", to = "number", firstOfSession = "boolean", origin = "Vector3?" }),
	-- PetRoleManager.updateTraining, one per power grant. origin = training deck (or avatar root).
	TrainingTick = table.freeze({ power = "number", powerTotal = "number", origin = "Vector3?" }),
	ChestReady = chestFields,
	ChestOpened = chestFields,
	-- EncounterRewards.bank after BankWrappers saved. tiers = tier name per banked wrapper;
	-- packCount = unopened packs in the profile after the bank.
	Banked = table.freeze({ count = "number", ids = "{ string }", tiers = "{ string }", packCount = "number" }),
	HubPacksGranted = table.freeze({ count = "number", tier = "string" }),
	PurchaseGranted = table.freeze({ text = "string" }),
	-- EncounterRewards.returnHome right before PivotTo(home).
	Teleport = table.freeze({ from = "Vector3?", to = "CFrame", reason = '"Beacon" | "Capacity"' }),
	-- EncounterRewards.onDeath. All won packs, including an interrupted reveal (0 during a bank).
	Death = table.freeze({ origin = "Vector3?", lost = "number", lossId = "string?" }),
	-- EncounterRewards.step when a zone newly enters this player's open set (not on first sample).
	GateOpened = table.freeze({ zoneKey = "string", origin = "Vector3?" }),
	-- EncounterRewards.step when the player's zone changes to a non-nil zone. biome = zone key
	-- (the roster has no biome field yet).
	ZoneEntered = table.freeze({ zoneKey = "string", title = "string", biome = "string" }),
	-- EncounterRewards.notice and PetRoleManager.onRequest replies with a message.
	Notice = table.freeze({ tone = "Tone", code = "string", text = "string" }),
	-- PetRoleManager Assign / AssignBest commit. places = { { place: number, species: string } }.
	Placed = table.freeze({ places = "{ { place: number, species: string } }", best = "boolean" }),
	ShardChange = table.freeze({ changes = "table", balance = "number" }),
	-- One receipt per transaction with all changed species and a featured promotion.
	Evolved = table.freeze({ species = "string", fromLevel = "number", toLevel = "number", all = "boolean", results = "table" }),
	-- Upgrade rank bought (F6 lines, M5 row). origin = lift deck for key "station" only.
	Upgraded = table.freeze({ key = "string", fromRank = "number", toRank = "number", origin = "Vector3?" }),
	-- Trail or aura equipped, unequipped or first unlocked (W4, T4). item rows: shared/Progression.
	GearChanged = table.freeze({
		slot = '"Trail" | "Aura"',
		item = "string?",
		previous = "string?",
		unlocked = "boolean",
		origin = "Vector3?",
	}),
	-- Rebirth committed (W6). Reference is a hard cut; the burst is behind the RebirthBurst flag.
	Reborn = table.freeze({ count = "number", multiplier = "number" }),
})

Contract.Tones = table.freeze({
	Info = "info",
	Error = "error",
	Milestone = "milestone",
	Warning = "warning",
	Hint = "hint",
})

-- Six owner flags (spec §8). Default false reproduces the reference; owner approval is open.
Contract.Flags = table.freeze({
	"RebirthBurst",
	"LowHpPulse",
	"ToastLanes",
	"EvolveBurst",
	"PickupSounds",
	"MenuFirstFrame",
})

-- Minor authored options, also default false and reported with the flags.
Contract.Options = table.freeze({
	"MoveReadyFlash",
	"ObjectivePunch",
	"UpgradeRowFlash",
	"ShortBumper",
	"ErrorBlip",
	"LevelChimePolicy",
	"PenChipStack",
})

-- Ambience (zone beds and spot sounds) and Cinematic (tutorial scene cues) follow the Sound effects
-- setting. The tutorial cinematic ducks every bus except Cinematic.
Contract.Buses = table.freeze({ "Music", "UI", "WorldSFX", "CastSFX", "Ambience", "Cinematic" })

-- Sound cue sheet (catalog "Sound cue sheet"). volume follows the measured relative weight;
-- minGap is the per-family rate limit in seconds. Assets are original and resolve at runtime.
-- Optional fields: loop (played with Sound.StartLoop), pitch = { low, high } (random per play),
-- streak = { step, idle, max } (pitch climbs across quick repeats), library (a sound-list cue whose
-- asset comes from Shared.SoundAssets; see reference-analysis/build/sound-design-list.md).
export type Cue = {
	bus: string,
	volume: number,
	minGap: number,
	row: string,
	loop: boolean?,
	pitch: { number }?,
	streak: { step: number, idle: number, max: number }?,
	library: boolean?,
}
local cues: { [string]: Cue } = {
	PortalWhoosh = table.freeze({ bus = "WorldSFX", volume = 0.85, minGap = 0.6, row = "W1" }),
	PackRip = table.freeze({ bus = "UI", volume = 0.85, minGap = 0.3, row = "P3" }),
	PlacementThunk = table.freeze({ bus = "WorldSFX", volume = 0.8, minGap = 0.04, row = "P7" }),
	ChestReveal = table.freeze({ bus = "WorldSFX", volume = 0.8, minGap = 0.5, row = "L3" }),
	LegendaryFlip = table.freeze({ bus = "UI", volume = 0.8, minGap = 0.2, row = "P4" }),
	FreeClaim = table.freeze({ bus = "UI", volume = 0.75, minGap = 0.4, row = "M4" }),
	PackArrival = table.freeze({ bus = "UI", volume = 0.7, minGap = 0.3, row = "P2" }),
	DailyClaim = table.freeze({ bus = "UI", volume = 0.6, minGap = 0.4, row = "M3" }),
	FirstLevelUp = table.freeze({ bus = "UI", volume = 0.65, minGap = 1.0, row = "F5" }),
	-- Authored: soft chime for later levels, rate-limited to one per 0.5 s (F5 build note).
	LevelChime = table.freeze({ bus = "UI", volume = 0.3, minGap = 0.5, row = "F5" }),
	-- Owned by each move's own audio (EchowingAudio); registered so the sheet is complete.
	SignatureCast = table.freeze({ bus = "WorldSFX", volume = 0.65, minGap = 0.3, row = "C5" }),
	BankArrival = table.freeze({ bus = "UI", volume = 0.55, minGap = 0.07, row = "L6" }),
	AuraUnlock = table.freeze({ bus = "UI", volume = 0.6, minGap = 0.4, row = "T4" }),
	ChestIgnition = table.freeze({ bus = "WorldSFX", volume = 0.6, minGap = 0.3, row = "L2" }),
	BossIntro = table.freeze({ bus = "WorldSFX", volume = 0.6, minGap = 1.0, row = "H8" }),
	TrailUnlock = table.freeze({ bus = "UI", volume = 0.55, minGap = 0.4, row = "T4" }),
	GateOpen = table.freeze({ bus = "WorldSFX", volume = 0.55, minGap = 0.8, row = "T3" }),
	FusionConfirm = table.freeze({ bus = "UI", volume = 0.5, minGap = 0.2, row = "P9" }),
	Rebirth = table.freeze({ bus = "UI", volume = 0.5, minGap = 1.0, row = "W6" }),
	-- The receipt and animation already schedule each unique beat. Coalesce beats that land together on a stalled frame.
	CardDeal = table.freeze({ bus = "UI", volume = 0.14, minGap = 0.008, row = "P3" }),
	-- Authored, plays only with the PickupSounds flag. Pitch +4 % per tick, resets after 0.6 s idle.
	Pickup = table.freeze({ bus = "WorldSFX", volume = 0.2, minGap = 0.08, row = "L1" }),
	ErrorBlip = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.15, row = "T2" }),
	UIClick = table.freeze({ bus = "UI", volume = 0.35, minGap = 0.05, row = "M2" }),
	ZoneStinger = table.freeze({ bus = "Music", volume = 0.5, minGap = 2.0, row = "T7" }),
}

-- BEGIN sound-list cues (generated by tools/sound_bank/build_cues.py from world/audio/manifest.csv; do not edit by hand)
-- 1. Interface
cues.UIHover = table.freeze({ bus = "UI", volume = 0.06, minGap = 0.11, row = "S1", library = true })
cues.UIClickPrimary = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.1, row = "S1", library = true })
cues.UIPanelOpen = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.12, row = "S1", library = true })
cues.UIPanelClose = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.1, row = "S1", library = true })
cues.UIShopRise = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.2, row = "S1", library = true })
cues.UITab = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.07, row = "S1", library = true })
cues.UIToggle = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.1, row = "S1", library = true })
cues.UISlider = table.freeze({ bus = "UI", volume = 0.2, minGap = 0.04, row = "S1", library = true })
cues.UIGridCascade = table.freeze({
	bus = "UI",
	volume = 0.2,
	minGap = 0.03,
	row = "S1",
	library = true,
	streak = table.freeze({ step = 0.03, idle = 0.5, max = 1.25 }),
})
cues.UIDialog = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.15, row = "S1", library = true })
cues.UIConfirm = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.12, row = "S1", library = true })
cues.UIEquip = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.1, row = "S1", library = true })
cues.UIUnequip = table.freeze({ bus = "UI", volume = 0.2, minGap = 0.07, row = "S1", library = true })
cues.UIPackTileSpin = table.freeze({ bus = "UI", volume = 0.25, minGap = 0.15, row = "S1", library = true })
cues.UICodeSuccess = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.35, row = "S1", library = true })
cues.UIPrompt = table.freeze({ bus = "WorldSFX", volume = 0.12, minGap = 0.35, row = "S1", library = true })
cues.UIPurchase = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.5, row = "S1", library = true })
cues.UIGiftSent = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.3, row = "S1", library = true })
-- 2. Toasts, alerts and timers
cues.ToastInfo = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.15, row = "S2", library = true })
cues.ToastMilestone = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.5, row = "S2", library = true })
cues.ToastWarning = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.2, row = "S2", library = true })
cues.ToastHint = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.12, row = "S2", library = true })
cues.ObjectiveDone = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.35, row = "S2", library = true })
cues.ZoneTitleType = table.freeze({ bus = "UI", volume = 0.12, minGap = 0.04, row = "S2", library = true })
cues.CountdownTick = table.freeze({ bus = "UI", volume = 0.3, minGap = 0.05, row = "S2", library = true })
cues.CountdownEnd = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.6, row = "S2", library = true })
cues.CooldownReady = table.freeze({ bus = "UI", volume = 0.3, minGap = 0.07, row = "S2", library = true })
cues.LowHealth = table.freeze({ bus = "UI", volume = 0.45, minGap = 0.5, row = "S2", library = true, loop = true })
cues.BuffStart = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.5, row = "S2", library = true })
cues.BuffEnd = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.75, row = "S2", library = true })
cues.OfferFlip = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.2, row = "S2", library = true })
cues.ServerLuck = table.freeze({ bus = "UI", volume = 0.4, minGap = 1, row = "S2", library = true })
-- 3. Economy and progression
cues.LootBurst = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.4,
	row = "S3",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.WalletRoll = table.freeze({ bus = "UI", volume = 0.2, minGap = 0.03, row = "S3", library = true })
cues.LevelPillar = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.2, row = "S3", library = true })
cues.UpgradeBought = table.freeze({
	bus = "UI",
	volume = 0.4,
	minGap = 0.15,
	row = "S3",
	library = true,
	streak = table.freeze({ step = 0.04, idle = 0.6, max = 1.5 }),
})
cues.TeamSlotBought = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.9, row = "S3", library = true })
cues.EvolveBurst = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.6, row = "S3", library = true })
cues.MoveUnlock = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.5, row = "S3", library = true })
cues.RebirthReady = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.33, row = "S3", library = true })
cues.FreeReady = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.6, row = "S3", library = true })
cues.IndexClaim = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.25, row = "S3", library = true })
cues.PotionUse = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.5, row = "S3", library = true })
cues.VendorEnter = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.15, row = "S3", library = true })
-- Assign Best staggers pads by 60 ms. Suppress only nearly simultaneous callbacks.
cues.PenPlace = table.freeze({
	bus = "WorldSFX",
	volume = 0.17,
	minGap = 0.008,
	row = "S3",
	library = true,
	streak = table.freeze({ step = 0.05, idle = 0.5, max = 1.5 }),
})
cues.PenTick = table.freeze({
	bus = "WorldSFX",
	volume = 0.045,
	minGap = 0.5,
	row = "S3",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PenPayout = table.freeze({ bus = "UI", volume = 0.4, minGap = 1, row = "S3", library = true })
cues.LeaderboardRank = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.85, row = "S3", library = true })
-- 4. Pack opening
cues.PackRibbon = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.15, row = "S4", library = true })
cues.PackPeel = table.freeze({ bus = "UI", volume = 0.35, minGap = 0.5, row = "S4", library = true, loop = true })
cues.PackMouthLight = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.25, row = "S4", library = true })
cues.PackEject = table.freeze({
	bus = "UI",
	volume = 0.18,
	minGap = 0.05,
	row = "S4",
	library = true,
	streak = table.freeze({ step = 0.06, idle = 0.6, max = 1.4 }),
})
cues.PackWrapperDrop = table.freeze({ bus = "UI", volume = 0.25, minGap = 0.2, row = "S4", library = true })
cues.CardFlipCommon = table.freeze({ bus = "UI", volume = 0.3, minGap = 0.1, row = "S4", library = true })
cues.CardFlipRare = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.25, row = "S4", library = true })
cues.LegendaryTell = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.2, row = "S4", library = true })
cues.MythicFlip = table.freeze({ bus = "UI", volume = 0.85, minGap = 1, row = "S4", library = true })
cues.CardNewTag = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.15, row = "S4", library = true })
cues.RevealAll = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.45, row = "S4", library = true })
cues.SkipOpening = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.2, row = "S4", library = true })
cues.PackReceipt = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.3, row = "S4", library = true })
cues.Collect = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.38, row = "S4", library = true })
cues.PackDrumroll = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.85, row = "S4", library = true })
-- 5. Training
cues.TrainingLift = table.freeze({
	bus = "WorldSFX",
	volume = 0.16,
	minGap = 0.25,
	row = "S5",
	library = true,
	pitch = table.freeze({ 0.96, 1.04 }),
})
cues.TrainingSetDown = table.freeze({
	bus = "WorldSFX",
	volume = 0.19,
	minGap = 0.25,
	row = "S5",
	library = true,
	pitch = table.freeze({ 0.96, 1.04 }),
})
cues.TrainingTierUp = table.freeze({ bus = "WorldSFX", volume = 0.18, minGap = 0.5, row = "S5", library = true })
-- 6. Player avatar
cues.FootGrass = table.freeze({
	bus = "WorldSFX",
	volume = 0.08,
	minGap = 0.15,
	row = "S6",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.FootStone = table.freeze({
	bus = "WorldSFX",
	volume = 0.08,
	minGap = 0.15,
	row = "S6",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.FootSand = table.freeze({
	bus = "WorldSFX",
	volume = 0.08,
	minGap = 0.2,
	row = "S6",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.FootSnow = table.freeze({
	bus = "WorldSFX",
	volume = 0.08,
	minGap = 0.23,
	row = "S6",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.FootMetal = table.freeze({
	bus = "WorldSFX",
	volume = 0.08,
	minGap = 0.14,
	row = "S6",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.Jump = table.freeze({
	bus = "WorldSFX",
	volume = 0.23,
	minGap = 0.08,
	row = "S6",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.Land = table.freeze({
	bus = "WorldSFX",
	volume = 0.21,
	minGap = 0.15,
	row = "S6",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PlayerHurt = table.freeze({
	bus = "UI",
	volume = 0.4,
	minGap = 0.15,
	row = "S6",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PackLoss = table.freeze({ bus = "UI", volume = 0.7, minGap = 1, row = "S6", library = true })
cues.Respawn = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.55, row = "S6", library = true })
cues.TrailLoop =
	table.freeze({ bus = "WorldSFX", volume = 0.045, minGap = 0.5, row = "S6", library = true, loop = true })
cues.AuraLoop = table.freeze({ bus = "WorldSFX", volume = 0.035, minGap = 0.5, row = "S6", library = true, loop = true })
-- 7. Combat core
cues.AvatarM1 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S7",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.AvatarE = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.23, row = "S7", library = true })
cues.AvatarF = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.25, row = "S7", library = true })
cues.AvatarR = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.45, row = "S7", library = true })
cues.AvatarQ = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.95, row = "S7", library = true })
cues.HitConfirm = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.06,
	row = "S7",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.CritHit = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.22, row = "S7", library = true })
cues.HitStop = table.freeze({ bus = "WorldSFX", volume = 0.2, minGap = 0.04, row = "S7", library = true })
cues.StreakTick = table.freeze({
	bus = "UI",
	volume = 0.4,
	minGap = 0.1,
	row = "S7",
	library = true,
	streak = table.freeze({ step = 0.06, idle = 5, max = 2 }),
})
cues.StreakLost = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.45, row = "S7", library = true })
cues.CastRejected = table.freeze({ bus = "UI", volume = 0.2, minGap = 0.07, row = "S7", library = true })
cues.PetDowned = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.38, row = "S7", library = true })
cues.PetHealed = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.6, row = "S7", library = true })
-- 9. Enemies and guardians
cues.EnemyTell = table.freeze({ bus = "WorldSFX", volume = 0.6, minGap = 0.12, row = "S9", library = true })
cues.EnemyWindup = table.freeze({ bus = "WorldSFX", volume = 0.13, minGap = 0.2, row = "S9", library = true })
cues.EnemyStrike = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.15, row = "S9", library = true })
cues.EnemyHurt = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.06,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyCanceled = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.2, row = "S9", library = true })
cues.EnemyKO = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.6, row = "S9", library = true })
cues.EnemyRespawn = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.4, row = "S9", library = true })
cues.EnemyStep = table.freeze({
	bus = "WorldSFX",
	volume = 0.05,
	minGap = 0.22,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyDash = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.35, row = "S9", library = true })
cues.EnemyStrikeZone1 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone2 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone3 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone4 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone5 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone6 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone7 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone8 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone9 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.EnemyStrikeZone10 = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S9",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.GuardianChallenge = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.5, row = "S9", library = true })
cues.GuardianRoar = table.freeze({ bus = "WorldSFX", volume = 0.7, minGap = 0.65, row = "S9", library = true })
cues.GuardianStagger = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.4, row = "S9", library = true })
cues.GuardianPhase = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.5, row = "S9", library = true })
cues.GuardianDefeat = table.freeze({ bus = "WorldSFX", volume = 0.8, minGap = 1, row = "S9", library = true })
cues.RespawnPlateTick = table.freeze({ bus = "WorldSFX", volume = 0.2, minGap = 0.05, row = "S9", library = true })
-- 10. Loot, chest, carry, bank and portal
cues.ChestDrop = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.35, row = "S10", library = true })
cues.ChestRattle = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.17, row = "S10", library = true })
cues.PackToss = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.17,
	row = "S10",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PackCarried = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.23, row = "S10", library = true })
cues.BagFull = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.25, row = "S10", library = true })
cues.PortalOpen = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.6, row = "S10", library = true })
cues.PortalLoop =
	table.freeze({ bus = "WorldSFX", volume = 0.3, minGap = 0.5, row = "S10", library = true, loop = true })
cues.HomeBeacon = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.38, row = "S10", library = true })
cues.BankSeal = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.5, row = "S10", library = true })
cues.GateLocked = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.4, row = "S10", library = true })
cues.GateRuneLoop =
	table.freeze({ bus = "WorldSFX", volume = 0.2, minGap = 0.5, row = "S10", library = true, loop = true })
cues.AscensionGate = table.freeze({ bus = "WorldSFX", volume = 0.8, minGap = 1, row = "S10", library = true })
cues.ShrineUnlock = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 1, row = "S10", library = true })
-- 11. Pets as creatures
cues.PetStepPaw = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S11",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PetStepHoof = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.15,
	row = "S11",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PetStepHeavy = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.25,
	row = "S11",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PetStepBug = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.05,
	row = "S11",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PetHop = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.23,
	row = "S11",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PetFlap = table.freeze({
	bus = "WorldSFX",
	volume = 0.5,
	minGap = 0.19,
	row = "S11",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PetHover =
	table.freeze({ bus = "WorldSFX", volume = 0.15, minGap = 0.5, row = "S11", library = true, loop = true })
cues.PetSwim = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.5, row = "S11", library = true })
cues.PetCall = table.freeze({
	bus = "WorldSFX",
	volume = 0.35,
	minGap = 2,
	row = "S11",
	library = true,
	pitch = table.freeze({ 0.92, 1.08 }),
})
cues.PetCastVocal = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.25, row = "S11", library = true })
cues.PetEquipCall = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.3, row = "S11", library = true })
cues.PetWarp = table.freeze({ bus = "WorldSFX", volume = 0.5, minGap = 0.4, row = "S11", library = true })
-- 12. Music
cues.HubBacking = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone1 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone2 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone3 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone4 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone5 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone6 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone7 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone8 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone9 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.MusicZone10 = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.CombatLayer = table.freeze({ bus = "Music", volume = 0.5, minGap = 0.5, row = "S12", library = true, loop = true })
cues.GuardianMusic =
	table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
for index = 1, 10 do
	cues["GuardianMusicZone" .. index] = cues.GuardianMusic
end
cues.GuardianTension =
	table.freeze({ bus = "Music", volume = 0.6, minGap = 0.5, row = "S12", library = true, loop = true })
cues.VictorySting = table.freeze({ bus = "Music", volume = 0.7, minGap = 0.2, row = "S12", library = true })
cues.DefeatSting = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.2, row = "S12", library = true })
cues.RebirthSting = table.freeze({ bus = "Music", volume = 0.7, minGap = 0.2, row = "S12", library = true })
cues.MusicFxOneShots = table.freeze({ bus = "Music", volume = 0.6, minGap = 0.2, row = "S12", library = true })
-- 13. Zone ambience
cues.AmbienceBedHub =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotHub = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedHomePlot =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceBedZone1 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone1 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone2 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone2 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone3 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone3 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone4 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone4 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone5 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone5 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone6 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone6 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone7 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone7 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone8 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone8 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone9 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone9 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
cues.AmbienceBedZone10 =
	table.freeze({ bus = "Ambience", volume = 0.6, minGap = 0.5, row = "S13", library = true, loop = true })
cues.AmbienceSpotZone10 = table.freeze({ bus = "Ambience", volume = 0.6, minGap = 1, row = "S13", library = true })
-- 14. Tutorial cinematic
cues.CineBed = table.freeze({ bus = "Cinematic", volume = 0.7, minGap = 0.5, row = "S14", library = true, loop = true })
cues.CineCut = table.freeze({ bus = "Cinematic", volume = 0.7, minGap = 0.2, row = "S14", library = true })
cues.CineStrike = table.freeze({ bus = "Cinematic", volume = 0.7, minGap = 0.2, row = "S14", library = true })
cues.CineFinal = table.freeze({ bus = "Cinematic", volume = 0.7, minGap = 1, row = "S14", library = true })
-- END sound-list cues

Contract.Cues = table.freeze(cues)

-- World UI roles (spec §5, world UI distance table). Root Size = UDim2.fromScale(width, height)
-- in studs with zero offsets; MaxDistance fixed per role; no distance scaling or UIScale.
export type WorldRole = { width: number, height: number, maxDistance: number, rows: string }
Contract.WorldRoles = table.freeze({
	Pickup = table.freeze({ width = 4, height = 1.1, maxDistance = 36, rows = "L4 pickup values" }),
	Training = table.freeze({ width = 6, height = 1.9, maxDistance = 36, rows = "F1" }),
	KillReward = table.freeze({ width = 6, height = 1.7, maxDistance = 36, rows = "F2" }),
	Streak = table.freeze({ width = 4.4, height = 1.6, maxDistance = 36, rows = "F4" }),
	Carry = table.freeze({ width = 2.4, height = 1, maxDistance = 44, rows = "L4" }),
	LevelGhost = table.freeze({ width = 4, height = 1, maxDistance = 36, rows = "F5" }),
	-- Authored PenChipStack option (L7/X3) at the pen income label's 32 studs.
	PenChip = table.freeze({ width = 3, height = 0.9, maxDistance = 32, rows = "L7 option" }),
})

-- Feedback ScreenGui layers (spec §4). All use IgnoreGuiInset = false,
-- ScreenInsets = DeviceSafeInsets and ResetOnSpawn = false.
Contract.Layers = table.freeze({
	FeedbackWash = 40,
	FeedbackToasts = 6,
	FeedbackScreenFx = 4,
})

-- Colour roles from our art tokens (build/03) and HudKit; never reference swatches. One hue per
-- meaning: cash, Power, level, error, milestone, warning and hint stay distinct.
local hex = Color3.fromHex
Contract.Colors = table.freeze({
	Navy = hex("15283B"),
	DeepBlue = hex("223B51"),
	Ink = hex("152239"), -- HudKit text stroke
	Parchment = hex("F3E5C9"),
	SeaGreen = hex("1E756D"),
	Brass = hex("DDA944"),
	Rust = hex("A34236"),
	PaleIce = hex("B6E7E4"),
	Cash = hex("F5C451"), -- HudKit Cash
	Power = hex("A57AEB"), -- HudKit Power
	Level = hex("F3E5C9"), -- parchment fill, brass rim
	LevelRim = hex("DDA944"),
	Info = Color3.new(1, 1, 1),
	Error = hex("EA596F"), -- HudKit Health: the readable rust-family red on dark ground
	Milestone = hex("55D578"), -- HudKit Upgrades green
	Warning = hex("F5AB37"), -- HudKit Shop orange
	Hint = hex("B6E7E4"), -- pale ice
})

-- Pet rarity tiers in catalogue order (PackReveal rarityOrder) with their ring colour.
Contract.Rarities = table.freeze({ "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret" })
Contract.RarityColors = table.freeze({
	Common = hex("F6E7C7"), -- HudKit Sand
	Uncommon = hex("55D578"), -- HudKit Upgrades
	Rare = hex("50AEEC"), -- HudKit Worlds
	Epic = hex("A470ED"), -- HudKit Pets
	Legendary = hex("DDA944"), -- brass
	Mythic = hex("EA596F"), -- HudKit Health
	Secret = hex("31CBCA"), -- HudKit Rebirth
})

function Contract.IsKind(kind: any): boolean
	return type(kind) == "string" and (Contract.Kinds :: any)[kind] ~= nil
end

return table.freeze(Contract)
