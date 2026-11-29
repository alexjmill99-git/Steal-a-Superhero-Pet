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
	Teleport = "Teleport",
	Death = "Death",
	GateOpened = "GateOpened",
	ZoneEntered = "ZoneEntered",
	Notice = "Notice",
	Placed = "Placed",
	Evolved = "Evolved",
	-- Economy kinds (emitted by PetRoleManager after a committed RoleRequest, id econ:<token>:<seq>).
	Upgraded = "Upgraded",
	GearChanged = "GearChanged",
	Reborn = "Reborn",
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
	-- PetRoleManager.updateTraining, one per rep. origin = training deck (or avatar root).
	TrainingTick = table.freeze({ power = "number", powerTotal = "number", origin = "Vector3?" }),
	-- EncounterRewards.grantGuardian with fit > 0. wrappers = tier names; carried = bag occupancy
	-- (revealed + reserved) after the grant.
	ChestReady = table.freeze({
		zoneKey = "string",
		origin = "Vector3?",
		wrappers = "{ string }",
		carried = "number",
		capacity = "number",
	}),
	-- EncounterRewards.openChest with fresh wrappers.
	ChestOpened = table.freeze({
		zoneKey = "string",
		origin = "Vector3?",
		wrappers = "{ string }",
		carried = "number",
		capacity = "number",
	}),
	-- EncounterRewards.bank after BankWrappers saved. tiers = tier name per banked wrapper;
	-- packCount = unopened packs in the profile after the bank.
	Banked = table.freeze({ count = "number", tiers = "{ string }", packCount = "number" }),
	-- EncounterRewards.returnHome right before PivotTo(home).
	Teleport = table.freeze({ from = "Vector3?", to = "CFrame", reason = '"Beacon" | "Capacity"' }),
	-- EncounterRewards.onDeath. lost = revealed packs lost (0 while a bank is in flight).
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
	-- PetRoleManager Evolve / EvolveAll commit; one receipt per promoted species. all = EvolveAll.
	Evolved = table.freeze({ species = "string", fromLevel = "number", toLevel = "number", all = "boolean" }),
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

Contract.Buses = table.freeze({ "Music", "UI", "WorldSFX" })

-- Sound cue sheet (catalog "Sound cue sheet"). volume follows the measured relative weight;
-- minGap is the per-family rate limit in seconds. Assets are original and resolve at runtime.
export type Cue = { bus: string, volume: number, minGap: number, row: string }
Contract.Cues = table.freeze({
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
	CardDeal = table.freeze({ bus = "UI", volume = 0.35, minGap = 0.1, row = "P3" }),
	-- Authored, plays only with the PickupSounds flag. Pitch +4 % per tick, resets after 0.6 s idle.
	Pickup = table.freeze({ bus = "WorldSFX", volume = 0.3, minGap = 0.08, row = "L1" }),
	TrainingRep = table.freeze({ bus = "WorldSFX", volume = 0.22, minGap = 0.15, row = "F1" }),
	ErrorBlip = table.freeze({ bus = "UI", volume = 0.4, minGap = 0.15, row = "T2" }),
	UIClick = table.freeze({ bus = "UI", volume = 0.35, minGap = 0.05, row = "M2" }),
	ZoneStinger = table.freeze({ bus = "Music", volume = 0.5, minGap = 2.0, row = "T7" }),
})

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
