--!strict
-- World 1 enemy roster: ten zones, field families, guardians and all 51 moves.
-- Single source for the server encounter, the client plates/animation and the cast VFX.
-- Contract: reference-analysis/build/phases/12-enemy-runtime-contract.md
-- Values: build/02-world-combat-and-content.md (zones 1–4), build/phases/11-mob-and-boss-abilities.md
-- (moves), build/phases/10-enemy-ui-measurements.md (plates), production/world-one-content-ledger.md.
-- Provenance tags: "ref" = displayed in footage, "proposal" = project tuning, "authored" = our own design
-- for an unfilmed slot (zones 8–10), adopted under the owner decision of 2026-11-28 (design the remaining
-- zones, mobs, bosses and abilities as the work proceeds; production/world-one-zones-5-10-design.md).
-- Authored rows keep the footprints that passed phases/14 and now carry one cast-effect family per move.
-- Proposal and authored rows stay Open for reference parity.

export type MovePart = {
	kind: string,
	anchor: string?,
	width: number?,
	length: number?,
	start: number?,
	radius: number?,
	inner: number?,
	outer: number?,
	side: number?,
	forward: number?,
	beat: number?,
}

export type Move = {
	key: string, -- stable actor/move key, e.g. "Pusher.ShortJab"
	name: string,
	parts: { MovePart },
	windup: number, -- seconds from visible warning to first impact
	recover: number, -- seconds from the final damaging beat until the next attack may start
	damage: { number }, -- raw avatar HP; index by pocket (1..3) for field moves, [1] for guardians
	dash: boolean?, -- mobile strike: root motion along the locked lane during release
	pose: string, -- animator pose family (EnemyAnimator)
	fx: string, -- release effect family (EnemyCastFx)
	source: string, -- ref | proposal | authored
}

local Roster = {}

local function lane(width: number, length: number, extra: { [string]: any }?): MovePart
	local p: { [string]: any } = { kind = "lane", anchor = "caster", width = width, length = length }
	for k, v in extra or {} do
		p[k] = v
	end
	return p :: any
end
local function selfDisc(radius: number): MovePart
	return { kind = "disc", anchor = "caster", radius = radius }
end
local function mark(radius: number, extra: { [string]: any }?): MovePart
	local p: { [string]: any } = { kind = "disc", anchor = "target", radius = radius }
	for k, v in extra or {} do
		p[k] = v
	end
	return p :: any
end
local function ring(inner: number, outer: number): MovePart
	return { kind = "ring", anchor = "caster", inner = inner, outer = outer }
end

local POCKET_SCALE = { 1.0, 1.15, 1.30 } -- later-field pocket multipliers, phases/11
local function round(n: number): number
	return math.floor(n + 0.5)
end
local function perPocket(base: number): { number }
	return { round(base * POCKET_SCALE[1]), round(base * POCKET_SCALE[2]), round(base * POCKET_SCALE[3]) }
end
local function scaled(values: { number }, factor: number): { number }
	return { round(values[1] * factor), round(values[2] * factor), round(values[3] * factor) }
end

-- Zone test damage constants D for zones 5–10 (phases/11 cast contract item 5).
Roster.ZoneDamage = { [5] = 1000, [6] = 6000, [7] = 18000, [8] = 40000, [9] = 80000, [10] = 160000 }
local D = Roster.ZoneDamage

-- proposal: standard hit as a share of level HP plus half the aura bonus, before Health
-- upgrades. Preserve move weights and a raw floor for underlevelled teams. At zone 10
-- with a high aura and rank 30 a standard hit takes ~24% of avatar HP, ~18% of L1 pet HP.
-- Proposal: allow several ordinary contacts during the longer fights (13 Dec balance brief).
local standard = { 16, 52, 95, 170 }
local pressure = { 0.24, 0.35, 0.4, 0.47, 0.68, 0.9, 1.15, 1.35, 1.55, 1.7 }
function Roster.GuardianDamage(zoneIndex: number, raw: number, basis: number, pet: boolean): number
	local weight = raw / (D[zoneIndex] or standard[zoneIndex])
	local hit = math.max(raw * 1.25, basis * pressure[zoneIndex] * weight)
	-- proposal: +10% to direct boss hits on players only (owner balance request, 15 Dec).
	return math.round(hit * (if pet then 0.8 else 1.1))
end

local moves: { [string]: Move } = {}
local function move(m: Move): Move
	assert(not moves[m.key], m.key)
	moves[m.key] = m
	return m
end

-- ── Ordinary moves (21) ─────────────────────────────────────────────────────────────────────────
local scoutSwing = { 14, 17, 20 }
local salvagerSweep = { 28, 34, 42 }
local acolyteLunge = { 60, 75, 90 }
move({ key = "Pusher.ShortJab", name = "Short jab", parts = { lane(5, 5) }, windup = 0.55, recover = 1.50, damage = { 3, 3, 3 }, pose = "jab", fx = "ceramicKnock", source = "proposal" })
move({ key = "Sweeper.CloseSweep", name = "Close sweep", parts = { selfDisc(8) }, windup = 0.80, recover = 1.75, damage = { 4, 4, 4 }, pose = "sweep", fx = "lowArc", source = "proposal" })
move({ key = "Charger.ShoulderCharge", name = "Shoulder charge", parts = { lane(6, 13) }, windup = 0.70, recover = 2.00, damage = { 5, 5, 5 }, dash = true, pose = "charge", fx = "dustTrail", source = "proposal" })
move({ key = "RelayScout.SignalSwing", name = "Signal swing", parts = { lane(5, 6) }, windup = 0.65, recover = 1.50, damage = scoutSwing, pose = "swing", fx = "toolArc", source = "proposal" })
move({ key = "RelayScout.RodPulse", name = "Rod pulse", parts = { selfDisc(9) }, windup = 0.90, recover = 1.50, damage = scaled(scoutSwing, 1.35), pose = "raiseBoth", fx = "greenRipple", source = "proposal" })
move({ key = "DuneSalvager.SpadeSweep", name = "Spade sweep", parts = { lane(7, 22) }, windup = 0.80, recover = 1.60, damage = salvagerSweep, pose = "sweepLow", fx = "sandWake", source = "proposal" })
move({ key = "DuneSalvager.ShieldDrop", name = "Shield drop", parts = { selfDisc(10) }, windup = 0.95, recover = 1.60, damage = salvagerSweep, pose = "overheadSlam", fx = "dustRing", source = "proposal" })
move({ key = "RimeAcolyte.SurveyLunge", name = "Survey lunge", parts = { lane(7, 23) }, windup = 0.85, recover = 1.80, damage = acolyteLunge, dash = true, pose = "lunge", fx = "frostLine", source = "proposal" })
move({ key = "RimeAcolyte.SurveyMark", name = "Survey mark", parts = { mark(10) }, windup = 1.00, recover = 1.80, damage = scaled(acolyteLunge, 1.25), pose = "point", fx = "iceTick", source = "proposal" })
move({ key = "VentStoker.VentPunch", name = "Vent punch", parts = { lane(6, 9) }, windup = 0.65, recover = 1.50, damage = perPocket(0.28 * D[5]), pose = "jab", fx = "emberPuff", source = "proposal" })
move({ key = "VentStoker.CinderStamp", name = "Cinder stamp", parts = { selfDisc(9) }, windup = 0.95, recover = 1.75, damage = perPocket(0.40 * D[5]), pose = "stamp", fx = "emberRing", source = "proposal" })
move({ key = "FilterScavenger.PressureJet", name = "Pressure jet", parts = { lane(6, 19) }, windup = 0.80, recover = 1.60, damage = perPocket(0.23 * D[6]), pose = "brace", fx = "greenJet", source = "proposal" })
move({ key = "FilterScavenger.CanisterDrop", name = "Canister drop", parts = { mark(9) }, windup = 1.00, recover = 1.90, damage = perPocket(0.34 * D[6]), pose = "underhand", fx = "vaporBurst", source = "proposal" })
move({ key = "SurgeLineman.ConductorDash", name = "Conductor dash", parts = { lane(6, 21) }, windup = 0.75, recover = 1.60, damage = perPocket(0.26 * D[7]), dash = true, pose = "charge", fx = "sparkTrail", source = "proposal" })
move({ key = "SurgeLineman.GroundContact", name = "Ground contact", parts = { mark(8) }, windup = 0.95, recover = 1.85, damage = perPocket(0.36 * D[7]), pose = "raiseBoth", fx = "boltDown", source = "proposal" })
-- Zones 8–10 (authored, owner decision 2026-11-28). Footprints, timing and damage are the phases/14 rows;
-- each move has its own effect family (EnemyCastFx authored families, Niagara /Game/EnemyVFX/Late/<fx>).
move({ key = "BraceWarden.BraceRam", name = "Brace ram", parts = { lane(8, 14) }, windup = 0.85, recover = 1.70, damage = perPocket(0.24 * D[8]), dash = true, pose = "guardRam", fx = "braceRam", source = "authored" })
move({ key = "BraceWarden.PlateRebound", name = "Plate rebound", parts = { selfDisc(11) }, windup = 1.00, recover = 1.90, damage = perPocket(0.35 * D[8]), pose = "shieldSlam", fx = "plateRebound", source = "authored" })
move({ key = "SightSurveyor.PointerCast", name = "Pointer cast", parts = { lane(5, 26) }, windup = 0.80, recover = 1.65, damage = perPocket(0.24 * D[9]), pose = "point", fx = "pointerCast", source = "authored" })
move({ key = "SightSurveyor.SurveyRing", name = "Survey ring", parts = { ring(4, 12) }, windup = 1.05, recover = 1.90, damage = perPocket(0.36 * D[9]), pose = "traceCircle", fx = "surveyRing", source = "authored" })
move({ key = "SealBearer.SealThrust", name = "Seal thrust", parts = { lane(7, 20) }, windup = 0.75, recover = 1.65, damage = perPocket(0.26 * D[10]), dash = true, pose = "lanceThrust", fx = "sealThrust", source = "authored" })
move({ key = "SealBearer.TwinStamps", name = "Twin stamps", parts = { mark(5, { side = -7 }), mark(5, { side = 7 }) }, windup = 1.05, recover = 1.95, damage = perPocket(0.40 * D[10]), pose = "spreadDrop", fx = "twinStamps", source = "authored" })

-- ── Guardian moves (30) ─────────────────────────────────────────────────────────────────────────
local function g(n: number): { number }
	return { round(n) }
end
-- Base seconds and dimensions below, before guardian speed and size scaling.
-- At 30 studs/s the longest escape (23.1 studs from the centre of the mark)
-- fits inside 3.2 seconds. Recovery includes the non-damaging storm tail.
move({ key = "YardCustodian.GaugeLane", name = "Gauge lane", parts = { lane(16, 36) }, windup = 2.65, recover = 1.32, damage = g(16), pose = "leadThrust", fx = "gaugeBeam", source = "proposal" })
move({ key = "YardCustodian.ArmStrike", name = "Arm strike", parts = { lane(17, 14) }, windup = 2.25, recover = 1.16, damage = g(7), pose = "plateKnock", fx = "ceramicKnock", source = "proposal" })
move({ key = "YardCustodian.PlateShockwave", name = "Plate shockwave", parts = { mark(17) }, windup = 3.20, recover = 1.65, damage = g(12), pose = "clapOverhead", fx = "shockRing", source = "proposal" })
-- proposal: Relay Grove only, 21 Dec 2026. v694 charge times and larger shapes before roster scaling.
move({ key = "RelayMarshal.SemaphoreLane", name = "Semaphore lane", parts = { lane(17, 39) }, windup = 2.80, recover = 1.35, damage = g(52), pose = "leadThrust", fx = "signalBeam", source = "proposal" })
move({ key = "RelayMarshal.ShutterFlash", name = "Shutter flash", parts = { lane(19, 17) }, windup = 2.25, recover = 1.16, damage = g(32), pose = "chestFlash", fx = "lampFlash", source = "proposal" })
move({ key = "RelayMarshal.RallyDisc", name = "Rally disc", parts = { mark(17.5) }, windup = 3.20, recover = 1.60, damage = g(40), pose = "spreadDrop", fx = "brassRipple", source = "proposal" })
-- Proposal: Sunwell v694 brief. Single guardian size pass gives a 23 x 60 beam,
-- 23.4 radius dial and three contiguous 21.6 x 20 eruption sections.
move({ key = "SunwellRegent.StaffSightline", name = "Staff sightline", parts = { lane(17, 48) }, windup = 2.75, recover = 1.35, damage = g(95), pose = "staffLevel", fx = "amberCore", source = "proposal" })
move({ key = "SunwellRegent.DialStrike", name = "Dial strike", parts = { mark(18) }, windup = 3.10, recover = 1.55, damage = g(120), pose = "staffPlant", fx = "dustRing", source = "proposal" })
move({ key = "SunwellRegent.ThreeEruptions", name = "Three eruptions", parts = {
	lane(16, 16, { start = 0, beat = 0 }),
	lane(16, 16, { start = 16, beat = 0.18 }),
	lane(16, 16, { start = 32, beat = 0.36 }),
}, windup = 3.20, recover = 1.65, damage = g(65), pose = "staffTip", fx = "sandEruption", source = "proposal" })
-- Owner: Yard v694 pacing and proposed Rime timings. Proposal: raw areas before guardian scale.
-- Resolved lanes are 20.3 x 52 and 25.7 x 63 before wall clipping. Disc diameter 46.8.
move({ key = "RimeAstronomer.LensPulse", name = "Lens pulse", parts = { lane(15, 42) }, windup = 2.30, recover = 1.16, damage = g(147), pose = "leadThrust", fx = "whitePulse", source = "proposal" })
-- Proposal: an unboosted Orbit lane used to deal 1.35 times neutral HP at level 60.
move({ key = "RimeAstronomer.OrbitLane", name = "Orbit lane", parts = { lane(19, 51) }, windup = 2.90, recover = 1.40, damage = g(210), pose = "ringsEdge", fx = "orbitStrike", source = "proposal" })
move({ key = "RimeAstronomer.OrbitCollapse", name = "Orbit collapse", parts = { mark(18) }, windup = 3.20, recover = 1.65, damage = g(170), pose = "clapOverhead", fx = "orbitCollapse", source = "proposal" })
-- Owner: Yard v694 pacing. Proposal: sizes below precede guardian scaling and enrage.
move({ key = "FurnaceWarden.FurnaceLane", name = "Furnace lane", parts = { lane(19, 42) }, windup = 2.75, recover = 1.35, damage = g(1.00 * D[5]), pose = "leadThrust", fx = "flameSeam", source = "proposal" })
move({ key = "FurnaceWarden.VentBurst", name = "Vent burst", parts = { selfDisc(20) }, windup = 2.95, recover = 1.45, damage = g(0.80 * D[5]), pose = "stamp", fx = "pressureFront", source = "proposal" })
move({ key = "FurnaceWarden.SlagFall", name = "Slag fall", parts = { mark(17) }, windup = 3.20, recover = 1.65, damage = g(1.20 * D[5]), pose = "raiseOne", fx = "slagDrop", source = "proposal" })
-- Proposal: floor 12 pressure cycle. Pre-scaling dimensions, one accepted beat each.
move({ key = "PurgeOverseer.FilterPurge", name = "Filter purge", parts = { lane(18, 44) }, windup = 2.65, recover = 1.32, damage = g(1.05 * D[6]), pose = "brace", fx = "greenJet", source = "proposal" })
move({ key = "PurgeOverseer.PressureDome", name = "Pressure dome", parts = { selfDisc(20) }, windup = 3.20, recover = 1.65, damage = g(1.20 * D[6]), pose = "hunchRaise", fx = "spikeCrown", source = "proposal" })
move({ key = "PurgeOverseer.SettlingCloud", name = "Settling cloud", parts = { mark(15) }, windup = 3.05, recover = 1.50, damage = g(0.70 * D[6]), pose = "raiseOne", fx = "cloudSettle", source = "proposal" })
-- proposal: Terrace v694 rehearsal, scaled once below. Keep the long lane for the 120-stud floor.
move({ key = "GildedConductor.ConductorLane", name = "Conductor lane", parts = { lane(18, 48) }, windup = 2.85, recover = 1.35, damage = g(1.00 * D[7]), pose = "leadThrust", fx = "sparkBeam", source = "proposal" })
move({ key = "GildedConductor.GroundBolt", name = "Ground bolt", parts = { mark(16) }, windup = 2.45, recover = 1.20, damage = g(1.00 * D[7]), pose = "raiseOne", fx = "boltDown", source = "proposal" })
move({ key = "GildedConductor.CrownDischarge", name = "Crown discharge", parts = { selfDisc(21) }, windup = 3.20, recover = 1.65, damage = g(1.30 * D[7]), pose = "spreadDrop", fx = "crownDischarge", source = "proposal" })
-- Zones 8–10 guardians (authored, owner decision 2026-11-28); footprints as verified in phases/14.
-- proposal: v694 pacing for the Span. Pre-scale dimensions. Preserve a 12.1-stud passage after scaling.
move({ key = "ButtressColossus.ButtressDrive", name = "Buttress drive", parts = { lane(18, 40) }, windup = 2.75, recover = 1.35, damage = g(0.95 * D[8]), pose = "wallDrive", fx = "buttressDrive", source = "proposal" })
move({ key = "ButtressColossus.Counterweight", name = "Counterweight", parts = { mark(18) }, windup = 3.05, recover = 1.55, damage = g(1.10 * D[8]), pose = "overheadSlam", fx = "counterweight", source = "proposal" })
move({ key = "ButtressColossus.TwinPress", name = "Twin press", parts = { lane(11, 40, { side = -10 }), lane(11, 40, { side = 10 }) }, windup = 3.20, recover = 1.65, damage = g(1.25 * D[8]), pose = "twinPress", fx = "twinPress", source = "proposal" })
-- Owner: Yard v694 guardian rework. Proposal: Seer timings and sizes before guardian scaling.
move({ key = "MeridianSeer.MeridianSight", name = "Meridian sight", parts = { lane(18, 56) }, windup = 2.55, recover = 1.25, damage = g(0.90 * D[9]), pose = "point", fx = "meridianSight", source = "proposal" })
move({ key = "MeridianSeer.SteppedOrbit", name = "Stepped orbit", parts = { ring(9, 25) }, windup = 3.10, recover = 1.55, damage = g(1.10 * D[9]), pose = "spreadDrop", fx = "steppedOrbit", source = "proposal" })
move({ key = "MeridianSeer.FallingMarkers", name = "Falling markers", parts = { mark(11.5, { beat = 0 }), mark(11.5, { forward = 16, beat = 0.30 }) }, windup = 3.20, recover = 1.65, damage = g(1.20 * D[9]), pose = "raiseOne", fx = "fallingMarkers", source = "proposal" })
-- Proposal for floor 20, Yard v694. Raw dimensions precede guardian scaling. Preserve both ClosingSeal offsets.
move({ key = "SpireSealkeeper.SealCleave", name = "Seal cleave", parts = { lane(19, 52) }, windup = 2.85, recover = 1.40, damage = g(1.00 * D[10]), pose = "overheadSlam", fx = "sealCleave", source = "authored" })
move({ key = "SpireSealkeeper.RecedingCrown", name = "Receding crown", parts = { ring(9, 25) }, windup = 3.20, recover = 1.60, damage = g(1.20 * D[10]), pose = "hunchRaise", fx = "recedingCrown", source = "authored" })
move({ key = "SpireSealkeeper.ClosingSeal", name = "Closing seal", parts = { mark(17, { beat = 0 }), lane(16, 46, { beat = 0.40 }) }, windup = 3.20, recover = 1.65, damage = g(1.35 * D[10]), pose = "sealClose", fx = "closingSeal", source = "authored" })

-- Footprint size pass (owner direction 2026-11-28: more range and size, still dodgeable at the
-- zone's expected trail speed). Values in the tables above are the phases/11 sheet; these factors
-- scale them once at load. Guardian casts grow more than field casts. Roster.Escape checks the
-- result against Zone.dodgeSpeed.
Roster.SIZE = {
	field = { width = 1.25, length = 1.2, radius = 1.2 },
	guardian = { width = 1.35, length = 1.25, radius = 1.3 },
}
local function guardianMove(key: string): boolean
	return #moves[key].damage == 1 -- guardian rows carry one damage value, field rows one per pocket
end
for key, m in moves do
	local f = if guardianMove(key) then Roster.SIZE.guardian else Roster.SIZE.field
	for _, part in m.parts do
		local p = part :: any
		if p.width then p.width = math.floor(p.width * f.width * 10 + 0.5) / 10 end
		if p.length then p.length = math.floor(p.length * f.length * 10 + 0.5) / 10 end
		if p.start then p.start = math.floor(p.start * f.length * 10 + 0.5) / 10 end
		if p.radius then p.radius = math.floor(p.radius * f.radius * 10 + 0.5) / 10 end
		if p.inner then p.inner = math.floor(p.inner * f.radius * 10 + 0.5) / 10 end
		if p.outer then p.outer = math.floor(p.outer * f.radius * 10 + 0.5) / 10 end
		if p.side then p.side = math.floor(p.side * f.width * 10 + 0.5) / 10 end
		if p.forward then p.forward = math.floor(p.forward * f.length * 10 + 0.5) / 10 end
	end
end

-- Owner: triple boss cast speed, including projected follow-up hits and recovery.
local GUARDIAN_CAST_SPEED = 3
for key, m in moves do
	if guardianMove(key) then
		m.windup /= GUARDIAN_CAST_SPEED
		m.recover /= GUARDIAN_CAST_SPEED
		for _, part in m.parts do
			if part.beat then
				part.beat = part.beat / GUARDIAN_CAST_SPEED
			end
		end
	else
		-- Keep in sync with FIELD_RECOVER_SCALE below.
		m.recover = math.floor(m.recover * 0.7 * 100 + 0.5) / 100
	end
end

Roster.Moves = moves

-- Escape check for one footprint part at an avatar speed (studs/s). Worst-case avatar start:
-- lane centreline, a self disc at melee distance from the caster, a mark at its centre, a ring at
-- mid-band. Returns (needed, available) studs; a move is dodgeable when needed <= available.
Roster.ESCAPE = { reaction = 0.30, efficiency = 0.85, halfWidth = 1.0, melee = 3.0 }
function Roster.Escape(part: MovePart, windup: number, speed: number): (number, number)
	local e = Roster.ESCAPE
	local needed
	if part.kind == "lane" then
		needed = (part.width or 0) * 0.5 + e.halfWidth
	elseif part.kind == "ring" then
		needed = ((part.outer or 0) - (part.inner or 0)) * 0.5 + e.halfWidth
	elseif part.anchor == "target" then
		needed = (part.radius or 0) + e.halfWidth
	else
		needed = math.max(0, (part.radius or 0) - e.melee) + e.halfWidth
	end
	return needed, speed * e.efficiency * math.max(0, windup - e.reaction)
end

-- ── Templates: wardrobe keys built by server/enemies/EnemyRigs ──────────────────────────────────
-- height = sole-to-top dressed target (studs); plate = track W × H (studs) and cutoff (studs).
export type Template = {
	key: string,
	displayName: string,
	guardian: boolean,
	height: number,
	shoulder: number?,
	plate: { width: number, height: number, cutoff: number },
	moves: { string }, -- move keys; ordinary: [1] primary, [2] every-third substitute; guardian: A, B, C
	order: { number }?, -- guardian rotation over `moves` indices
	source: string,
}

local templates: { [string]: Template } = {}
local function template(t: Template)
	templates[t.key] = t
end

-- Launch nameplates (phases/10 table). Later families: track ≈ 0.9 × mob height, 0.7 × guardian height.
template({ key = "Pusher", displayName = "Pusher", guardian = false, height = 5.0, plate = { width = 4.55, height = 0.68, cutoff = 52 }, moves = { "Pusher.ShortJab" }, source = "proposal" })
template({ key = "Sweeper", displayName = "Sweeper", guardian = false, height = 5.0, plate = { width = 4.75, height = 0.71, cutoff = 52 }, moves = { "Sweeper.CloseSweep" }, source = "proposal" })
template({ key = "Charger", displayName = "Charger", guardian = false, height = 5.0, plate = { width = 4.75, height = 0.71, cutoff = 52 }, moves = { "Charger.ShoulderCharge" }, source = "proposal" })
template({ key = "RelayScout", displayName = "Relay Scout", guardian = false, height = 5.2, plate = { width = 4.60, height = 0.69, cutoff = 58 }, moves = { "RelayScout.SignalSwing", "RelayScout.RodPulse" }, source = "proposal" })
template({ key = "DuneSalvager", displayName = "Dune Salvager", guardian = false, height = 5.35, plate = { width = 4.75, height = 0.71, cutoff = 62 }, moves = { "DuneSalvager.SpadeSweep", "DuneSalvager.ShieldDrop" }, source = "proposal" })
template({ key = "RimeAcolyte", displayName = "Rime Acolyte", guardian = false, height = 5.65, plate = { width = 4.90, height = 0.74, cutoff = 64 }, moves = { "RimeAcolyte.SurveyLunge", "RimeAcolyte.SurveyMark" }, source = "proposal" })
template({ key = "YardCustodian", displayName = "Yard Custodian", guardian = true, height = 8.5, shoulder = 4.8, plate = { width = 6.30, height = 0.88, cutoff = 95 }, moves = { "YardCustodian.GaugeLane", "YardCustodian.ArmStrike", "YardCustodian.PlateShockwave" }, order = { 1, 2, 3, 2 }, source = "proposal" })
template({ key = "RelayMarshal", displayName = "Relay Marshal", guardian = true, height = 9.3, shoulder = 5.3, plate = { width = 6.55, height = 0.92, cutoff = 105 }, moves = { "RelayMarshal.SemaphoreLane", "RelayMarshal.ShutterFlash", "RelayMarshal.RallyDisc" }, order = { 1, 2, 3, 2 }, source = "proposal" })
template({ key = "SunwellRegent", displayName = "Sunwell Regent", guardian = true, height = 10.0, shoulder = 5.8, plate = { width = 6.90, height = 0.97, cutoff = 150 }, moves = { "SunwellRegent.StaffSightline", "SunwellRegent.DialStrike", "SunwellRegent.ThreeEruptions" }, order = { 1, 2, 3 }, source = "proposal" })
template({ key = "RimeAstronomer", displayName = "Rime Astronomer", guardian = true, height = 11.0, shoulder = 6.0, plate = { width = 7.70, height = 1.08, cutoff = 155 }, moves = { "RimeAstronomer.LensPulse", "RimeAstronomer.OrbitLane", "RimeAstronomer.OrbitCollapse" }, order = { 1, 2, 1, 3 }, source = "proposal" })
-- Zones 5–7: recorded families, original counterparts (handoff §6). Names are project proposals.
template({ key = "VentStoker", displayName = "Vent Stoker", guardian = false, height = 5.3, plate = { width = 4.80, height = 0.72, cutoff = 60 }, moves = { "VentStoker.VentPunch", "VentStoker.CinderStamp" }, source = "proposal" })
template({ key = "FurnaceWarden", displayName = "Furnace Warden", guardian = true, height = 11.5, shoulder = 6.6, plate = { width = 8.0, height = 1.12, cutoff = 150 }, moves = { "FurnaceWarden.FurnaceLane", "FurnaceWarden.VentBurst", "FurnaceWarden.SlagFall" }, order = { 1, 2, 1, 3 }, source = "proposal" })
template({ key = "FilterScavenger", displayName = "Filter Scavenger", guardian = false, height = 5.4, plate = { width = 4.85, height = 0.73, cutoff = 60 }, moves = { "FilterScavenger.PressureJet", "FilterScavenger.CanisterDrop" }, source = "proposal" })
template({ key = "PurgeOverseer", displayName = "Purge Overseer", guardian = true, height = 12.0, shoulder = 7.0, plate = { width = 8.4, height = 1.18, cutoff = 150 }, moves = { "PurgeOverseer.FilterPurge", "PurgeOverseer.PressureDome", "PurgeOverseer.SettlingCloud" }, order = { 1, 3, 2 }, source = "proposal" })
template({ key = "SurgeLineman", displayName = "Surge Lineman", guardian = false, height = 5.5, plate = { width = 4.95, height = 0.74, cutoff = 60 }, moves = { "SurgeLineman.ConductorDash", "SurgeLineman.GroundContact" }, source = "proposal" })
template({ key = "GildedConductor", displayName = "Gilded Conductor", guardian = true, height = 12.5, shoulder = 6.8, plate = { width = 8.75, height = 1.22, cutoff = 150 }, moves = { "GildedConductor.ConductorLane", "GildedConductor.GroundBolt", "GildedConductor.CrownDischarge" }, order = { 2, 1, 2, 3 }, source = "proposal" })
-- Zones 8–10: authored families (owner decision 2026-11-28; looks in EnemyRigs, kits above).
template({ key = "BraceWarden", displayName = "Brace Warden", guardian = false, height = 6.3, plate = { width = 5.0, height = 0.75, cutoff = 60 }, moves = { "BraceWarden.BraceRam", "BraceWarden.PlateRebound" }, source = "authored" })
template({ key = "ButtressColossus", displayName = "Buttress Colossus", guardian = true, height = 13.0, shoulder = 8.0, plate = { width = 9.1, height = 1.27, cutoff = 150 }, moves = { "ButtressColossus.ButtressDrive", "ButtressColossus.Counterweight", "ButtressColossus.TwinPress" }, order = { 1, 2, 3 }, source = "authored" })
template({ key = "SightSurveyor", displayName = "Sight Surveyor", guardian = false, height = 5.6, plate = { width = 5.0, height = 0.75, cutoff = 60 }, moves = { "SightSurveyor.PointerCast", "SightSurveyor.SurveyRing" }, source = "authored" })
template({ key = "MeridianSeer", displayName = "Meridian Seer", guardian = true, height = 13.5, shoulder = 7.2, plate = { width = 9.45, height = 1.32, cutoff = 150 }, moves = { "MeridianSeer.MeridianSight", "MeridianSeer.SteppedOrbit", "MeridianSeer.FallingMarkers" }, order = { 1, 2, 1, 3 }, source = "authored" })
template({ key = "SealBearer", displayName = "Seal Bearer", guardian = false, height = 5.7, plate = { width = 5.1, height = 0.77, cutoff = 60 }, moves = { "SealBearer.SealThrust", "SealBearer.TwinStamps" }, source = "authored" })
template({ key = "SpireSealkeeper", displayName = "Spire Sealkeeper", guardian = true, height = 14.0, shoulder = 7.6, plate = { width = 9.8, height = 1.37, cutoff = 150 }, moves = { "SpireSealkeeper.SealCleave", "SpireSealkeeper.RecedingCrown", "SpireSealkeeper.ClosingSeal" }, order = { 1, 2, 3, 1, 3 }, source = "authored" })

Roster.Templates = templates

-- ── Zones ───────────────────────────────────────────────────────────────────────────────────────
export type Pocket = { count: number, level: number, hp: number, templates: { string } }
export type Zone = {
	index: number,
	key: string, -- Workspace.WorldReview.Regions.<key>
	dodgeSpeed: number, -- expected avatar walk speed with the zone's trail (base 30 + trail bonus)
	title: string,
	guardianId: string, -- stable distinct-clear ID
	field: {
		speed: number,
		aggro: number,
		leash: number,
		respawn: number,
		markRange: number,
		pockets: { Pocket },
	},
	guardian: { template: string, level: number, hp: number, speed: number, respawn: number, markRange: number },
	requires: string?, -- preceding guardianId
	source: string,
}

local zones: { Zone } = {}
local function zone(z: Zone)
	z.index = #zones + 1
	table.insert(zones, z)
end

local YARD_MIX = { "Pusher", "Charger", "Sweeper", "Pusher" }
zone({ index = 0, key = "CalibrationYard", dodgeSpeed = 30, title = "Calibration Yard", guardianId = "W1.Custodian", source = "ref",
	field = { speed = 24, aggro = 34, leash = 60, respawn = 8, markRange = 21, pockets = {
		{ count = 3, level = 1, hp = 12, templates = YARD_MIX },
		{ count = 3, level = 1, hp = 12, templates = { "Charger", "Sweeper", "Pusher" } },
		{ count = 4, level = 1, hp = 12, templates = { "Pusher", "Charger", "Pusher", "Sweeper" } },
	} },
	-- proposal: Fresh 01:29 shows 150 HP. At 6,744 earned Power the avatar and Echowing can each
	-- crit for 623. Let the Custodian survive both opening hits (owner, 12 Dec 2026).
	guardian = { template = "YardCustodian", level = 5, hp = 1500, speed = 11, respawn = 100, markRange = 21 } })
-- Proposal for zones 2–10: field HP follows entry damage at 1 / 1.45 / 2 pocket weights.
-- Guardian HP uses earned team throughput and the 13 Dec owner fight windows.
-- See tools/progression/world1_validation. Cash, Power and chest odds stay independent of HP.
zone({ index = 0, key = "RelayGrove", dodgeSpeed = 38, title = "Relay Grove", guardianId = "W1.Marshal", requires = "W1.Custodian", source = "ref",
	field = { speed = 30, aggro = 40, leash = 66, respawn = 11, markRange = 22, pockets = {
		{ count = 4, level = 10, hp = 1100, templates = { "RelayScout" } },
		{ count = 4, level = 12, hp = 1595, templates = { "RelayScout" } },
		{ count = 4, level = 14, hp = 2200, templates = { "RelayScout" } },
	} },
	guardian = { template = "RelayMarshal", level = 18, hp = 17000, speed = 13, respawn = 100, markRange = 30 } })
zone({ index = 0, key = "SunwellBasin", dodgeSpeed = 45, title = "Sunwell Basin", guardianId = "W1.Regent", requires = "W1.Marshal", source = "ref",
	field = { speed = 36, aggro = 44, leash = 72, respawn = 14, markRange = 22, pockets = {
		{ count = 4, level = 25, hp = 11500, templates = { "DuneSalvager" } },
		{ count = 4, level = 28, hp = 16675, templates = { "DuneSalvager" } },
		{ count = 4, level = 31, hp = 23000, templates = { "DuneSalvager" } },
	} },
	guardian = { template = "SunwellRegent", level = 35, hp = 420000, speed = 15, respawn = 100, markRange = 38 } })
zone({ index = 0, key = "RimeArray", dodgeSpeed = 52, title = "Rime Array", guardianId = "W1.Astronomer", requires = "W1.Regent", source = "ref",
	field = { speed = 42, aggro = 46, leash = 76, respawn = 18, markRange = 22, pockets = {
		{ count = 4, level = 45, hp = 260000, templates = { "RimeAcolyte" } },
		{ count = 4, level = 50, hp = 377000, templates = { "RimeAcolyte" } },
		{ count = 5, level = 54, hp = 520000, templates = { "RimeAcolyte" } },
	} },
	guardian = { template = "RimeAstronomer", level = 60, hp = 15e6, speed = 17, respawn = 100, markRange = 42 } })
-- Historical field HP references before the balance pass. Fresh Cinder Works 19:06.4, 19:45, 20:04.
zone({ index = 0, key = "CinderWorks", dodgeSpeed = 60, title = "Cinder Works", guardianId = "W1.Infernus", requires = "W1.Astronomer", source = "ref",
	field = { speed = 48, aggro = 46, leash = 78, respawn = 20, markRange = 22, pockets = {
		{ count = 4, level = 75, hp = 6e6, templates = { "VentStoker" } },
		{ count = 4, level = 80, hp = 8.7e6, templates = { "VentStoker" } },
		{ count = 4, level = 85, hp = 1.2e7, templates = { "VentStoker" } },
	} },
	guardian = { template = "FurnaceWarden", level = 95, hp = 575e6, speed = 18, respawn = 100, markRange = 45 } })
-- Historical HP: Fresh 26:03, 35:34 and 35:47.6.
zone({ index = 0, key = "ReclaimYard", dodgeSpeed = 70, title = "Reclamation Yard", guardianId = "W1.Vespertilio", requires = "W1.Infernus", source = "ref",
	field = { speed = 54, aggro = 46, leash = 78, respawn = 20, markRange = 22, pockets = {
		{ count = 4, level = 115, hp = 3.6e8, templates = { "FilterScavenger" } },
		{ count = 4, level = 120, hp = 5.22e8, templates = { "FilterScavenger" } },
		{ count = 4, level = 125, hp = 7.2e8, templates = { "FilterScavenger" } },
	} },
	guardian = { template = "PurgeOverseer", level = 140, hp = 690e9, speed = 19, respawn = 100, markRange = 40 } })
-- Historical HP: Fresh 37:09, 38:21 and 38:48.3.
zone({ index = 0, key = "ConductorTerrace", dodgeSpeed = 80, title = "Conductor Terrace", guardianId = "W1.Aureus", requires = "W1.Vespertilio", source = "ref",
	field = { speed = 60, aggro = 46, leash = 80, respawn = 20, markRange = 22, pockets = {
		{ count = 4, level = 165, hp = 1.85e12, templates = { "SurgeLineman" } },
		{ count = 4, level = 170, hp = 2.6825e12, templates = { "SurgeLineman" } },
		{ count = 4, level = 175, hp = 3.7e12, templates = { "SurgeLineman" } },
	} },
	guardian = { template = "GildedConductor", level = 195, hp = 4.7e15, speed = 20, respawn = 100, markRange = 45 } })
-- Zones 8–10: authored under the owner decision of 2026-11-28. Levels and speeds keep the earlier
-- engineering values; reference parity stays Open until footage exists.
zone({ index = 0, key = "BulwarkSpan", dodgeSpeed = 80, title = "Bulwark Span", guardianId = "W1.Formidulosus", requires = "W1.Aureus", source = "authored",
	field = { speed = 62, aggro = 46, leash = 80, respawn = 20, markRange = 22, pockets = {
		{ count = 4, level = 210, hp = 5.7e15, templates = { "BraceWarden" } },
		{ count = 4, level = 218, hp = 8.265e15, templates = { "BraceWarden" } },
		{ count = 4, level = 226, hp = 1.14e16, templates = { "BraceWarden" } },
	} },
	guardian = { template = "ButtressColossus", level = 245, hp = 8.4e18, speed = 20, respawn = 100, markRange = 45 } })
zone({ index = 0, key = "MeridianReach", dodgeSpeed = 92, title = "Meridian Reach", guardianId = "W1.Astra", requires = "W1.Formidulosus", source = "authored",
	field = { speed = 66, aggro = 46, leash = 80, respawn = 20, markRange = 22, pockets = {
		{ count = 4, level = 260, hp = 1.8e19, templates = { "SightSurveyor" } },
		{ count = 4, level = 268, hp = 2.61e19, templates = { "SightSurveyor" } },
		{ count = 4, level = 276, hp = 3.6e19, templates = { "SightSurveyor" } },
	} },
	guardian = { template = "MeridianSeer", level = 295, hp = 2.5e22, speed = 21, respawn = 100, markRange = 45 } })
zone({ index = 0, key = "SealSpire", dodgeSpeed = 92, title = "Seal Spire", guardianId = "W1.Empyreus", requires = "W1.Astra", source = "authored",
	field = { speed = 68, aggro = 46, leash = 80, respawn = 20, markRange = 22, pockets = {
		{ count = 4, level = 310, hp = 3.6e22, templates = { "SealBearer" } },
		{ count = 4, level = 318, hp = 5.22e22, templates = { "SealBearer" } },
		{ count = 4, level = 326, hp = 7.2e22, templates = { "SealBearer" } },
	} },
	-- proposal: the final field's Power payouts support a sustained fight without skipping
	-- the final guardian's rotation. Game 3 shows the ninth guardian at 24:00; tenth HP is open.
	guardian = { template = "SpireSealkeeper", level = 345, hp = 7.5e25, speed = 22, respawn = 100, markRange = 45 } })

Roster.Zones = zones
Roster.ZoneByKey = {} :: { [string]: Zone }
for _, z in zones do
	Roster.ZoneByKey[z.key] = z
end

-- Shared AI timing (build/02 ordinary AI). Reference: mobs start running within ~0.3-0.5 s of the "!"
-- and close at about the player's own speed (A 02:12-02:14, 05:16-05:18, Fresh 01:09-01:11).
Roster.NOTICE_TIME = 0.28
Roster.FIELD_RECOVER_SCALE = 0.7 -- field recover times above are scaled once at load (owner: more aggression)
Roster.GROUP_PULL = 30 -- pocket-mates within this many studs of a noticing mob join the chase
Roster.EMPTY_FIELD_RESET = 15
Roster.EMPTY_COURT_RESET = 8
Roster.CHALLENGE_AFTER = 8
Roster.FIELD_CONTRIBUTION_AGE = 12
Roster.FIELD_CONTRIBUTION_RANGE = 75
Roster.MAX_POCKET_WINDUPS = 2

-- Stable life identity: "<ZoneKey>.P<pocket>.<slot>" or "<ZoneKey>.Guardian", plus EnemyGeneration.
function Roster.SlotId(zoneKey: string, pocket: number?, slot: number?): string
	if pocket then
		return ("%s.P%d.%d"):format(zoneKey, pocket, slot or 1)
	end
	return zoneKey .. ".Guardian"
end

-- Template key for an ordinary slot (Yard mixes three looks per pocket).
function Roster.SlotTemplate(z: Zone, pocket: number, slot: number): string
	local list = z.field.pockets[pocket].templates
	return list[(slot - 1) % #list + 1]
end

-- Ordinary rotation: Yard actors use their single move; later fields substitute the second move on
-- every third committed cast of a life (casts 3, 6, 9 …). Guardians follow `order`.
function Roster.NextMove(t: Template, castCount: number): (Move, number)
	if t.guardian then
		local order = t.order or { 1, 2, 3 }
		local step = castCount % #order + 1
		return moves[t.moves[order[step]]], step
	end
	if #t.moves > 1 and (castCount + 1) % 3 == 0 then
		return moves[t.moves[2]], 2
	end
	return moves[t.moves[1]], 1
end

-- Match Progression.Short through the finale. Progression requires Roster, so avoid a cycle.
function Roster.Short(n: number): string
	n = math.max(0, n)
	for _, unit in { { 1e33, "Dc" }, { 1e30, "No" }, { 1e27, "Oc" }, { 1e24, "Sp" }, { 1e21, "Sx" }, { 1e18, "Qn" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } } do
		if n >= unit[1] then
			local digits = string.format("%.2f", n / unit[1]):gsub("0+$", ""):gsub("%.$", "")
			return digits .. unit[2]
		end
	end
	return tostring(math.floor(n + 0.5))
end

function Roster.Count(): (number, number)
	local ordinary, guardian = 0, 0
	for _, m in moves do
		if m.key:match("^[^.]+") and templates[m.key:match("^[^.]+") :: string].guardian then
			guardian += 1
		else
			ordinary += 1
		end
	end
	return ordinary, guardian
end

return Roster
