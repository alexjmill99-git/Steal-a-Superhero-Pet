--!strict
-- Owner trial: keep the classic catalog wardrobe on articulated stock R15 bodies.
-- Templates are dressed, measured and scaled once, then cloned for each encounter.
-- The offline rig uses the same fifteen-part joint and attachment contract.
-- ── Catalog items (asset id · catalog name · type) ──────────────────────────────────────────────
-- Shared Yard trousers   16187151075      work jeans                                       Pants
-- Pusher                 (no shirt: cream torso body colour, bare yellow arms)
--                        12127743738      Tool Belt                                        Waist
-- Sweeper                (no shirt: teal torso body colour, bare yellow arms)
--                        139775577845550  Right Arm Shield (R6)                            Shoulder
-- Charger                5962445924       Plain Orange Shirt (Epic People Gang)            Shirt
--                        108518329304807  White Right Shoulder Gold Armor                  Shoulder
-- RelayScout             6360872845       Park Ranger [+]                                  Shirt
--                        5973081393       Plain Black Pants (Epic People Gang)             Pants
--                        13514903848      Forest Green Everest Hood                        Hat
--                        9240208744       Tactical Radio Backpack                          Back
-- DuneSalvager           10934858481      Desert Camo [+]                                  Shirt
--                        10934862919      Desert Camo [-]                                  Pants
--                        112084899010159  White Desert Shemagh with goggles                Hat
--                        135998813241011  Bullet Belt Bandolier                            Front
-- RimeAcolyte            80040455660392   Sovereign Ninja Warrior                          Shirt
--                        2652275639       Ninja Pants                                      Pants
--                        15945168307      Ninja Mask (white band)                          FaceAccessory
--                        14312132070      Katana                                           Back
-- VentStoker             9006527896       magma                                            Shirt
--                        6055970459       Lava                                             Pants
--                        17134038186      Demon Horns (black)                              Hat
-- FilterScavenger        4780702963       Yellow Hazmat [+]                                Shirt
--                        4780710402       Yellow Hazmat [-]                                Pants
--                        6201721923       Yellow Hazmat Hood                               Hat
--                        13582668018      gas mask                                         FaceAccessory
-- SurgeLineman           13657212213      Electrician Outfit (Top)                         Shirt
--                        5973081393       Plain Black Pants (Epic People Gang)             Pants
--                        12717297821      Yellow Hard Hat                                  Hat
--                        132794459079105  Blue Lightning Bolt Wings                        Back
-- Zones 8–10: authored, owner decision 2026-11-28 (no footage; see 15-mob-wardrobe-review.md). Loaded names in [ ].
-- BraceWarden            1022323497       Steel Plate Armor [+] (Grand Forge)              Shirt
--                        1022323352       Steel Plate Armor [-] (Grand Forge)              Pants
--                        7730749857       Crusader Great Helm [GreatHelm]                  Hat
--                        16924876665      Great Helmet Crest - Yellow & Blue Wings         Hat
--                                         [GreathelmCrestTannhaeuserYellowBlue]
--                        (hand-made navy tower shield on the left arm, see below)
-- SightSurveyor          12778695648      Blue star robe (Shadow Studio$)                  Shirt
--                        12778697476      Blue star robe (Shadow Studio$)                  Pants
--                        17187337578      Starry blue wizard hood                          Hat
--                        82037176420601   Steampunk Goggles (brass, blue lenses)           FaceAccessory
--                        129570808902177  Celestial Pirate Telescope&Compass [PirateAccessories] Waist
-- SealBearer             5122533539       White_Gold_Armor                                 Shirt
--                        3711976410       White Gold Armor                                 Pants
--                        97145346698984   Golden Helm Gold Knight Helmet (winged) [Golden Helm] Hat
--                        6503401221       White Feather Purity Wings                       Back
--                        (hand-made seal shield on the left arm, see below)
-- YardCustodian          14044679440      Construction-Worker                              Shirt
--                        5973084159       Plain Dark Blue Pants (Epic People Gang)         Pants
--                        14449295729      White Hard Hat                                   Hat
--                        139775577845550  Right Arm Shield (R6)                            Shoulder
--                        18970779951      Elbow-Pad Left Black [R6]                        Shoulder
-- RelayMarshal           5852884145       Ranger Coat +                                    Shirt
--                        5973081393       Plain Black Pants (Epic People Gang)             Pants
--                        13335289         Ranger Hat (Roblox)                              Hat
--                        7747978279       Lantern                                          Waist
-- SunwellRegent          6444688342       Sultan's vizier                                  Shirt
--                        5973081393       Plain Black Pants (Epic People Gang)             Pants
--                        90774840131447   Black Dynasty Turban                             Hat
--                        86849631699792   White Gold eclipse royal mantle                  Back
-- RimeAstronomer         126820822734007  Blue star classic wizard                         Shirt
--                        (no pants: navy leg body colour)
--                        91513557647215   Ice Blue Hood                                    Hat
--                        80940561797422   Sable Saturn Rings                               Neck
-- FurnaceWarden          4191579376       Magma                                            Shirt
--                        3227321825       Lava                                             Pants
--                        17134038186      Demon Horns (black)                              Hat
--                        10832141         Welding Mask (Roblox)                            FaceAccessory
--                        18323782791      Dark Cape                                        Back
-- PurgeOverseer          6567674418       Black Hazmat [+]                                 Shirt
--                        6567679802       Black Hazmat [-]                                 Pants
--                        117185842780767  Plague Doctor (hooded)                           Hat
--                        4904336432       Oxygen Tank                                      Back
-- GildedConductor        14572523828      Black Uniform with Gold Adornments               Shirt
--                        5973081393       Plain Black Pants (Epic People Gang)             Pants
--                        11453532         Winged Helmet (Roblox)                           Hat
--                        134087261        Gold Visor (Roblox)                              FaceAccessory
-- Zone 8–10 guardians: authored, owner decision 2026-11-28.
-- ButtressColossus       1022323497       Steel Plate Armor [+] (Grand Forge)              Shirt
--                        1022323352       Steel Plate Armor [-] (Grand Forge)              Pants
--                        121684262079074  Dark Iron Dominus [defaultAccessory]             Hat
--                        15270630765      2D Dominus Eyes - Gold (V2) [V2EyesGold]         Hat
--                        88918265972954   Medieval Knight Pauldron - Left [Circle.011]     Shoulder
--                        75932208519397   Medieval Knight Right Pauldron [Cube.002Accessory] Shoulder
--                        (hand-made pair of navy tower shields, see below)
-- MeridianSeer           87322218698834   Celestial Robe (The UGC Cartel)                  Shirt
--                        107721089816622  Celestial Robe Bottom (The UGC Cartel)           Pants
--                        92879723648080   Galaxy Cartoony Dominus [Meshes/GalaxyFixing2]   Hat
--                        (hand-made orb staff in the right hand, see below)
-- SpireSealkeeper        5122533539       White_Gold_Armor                                 Shirt
--                        3711976410       White Gold Armor                                 Pants
--                        105882274117929  Angel Dominus (white hood, halo) [MeshPartAccessory] Hat
--                        16749115002      Angelic Six Wings                                Back
--                        105692827289065  Radiant Halo in gold [Meshes/halo2 (1)Accessory] Back
-- Faces: default smile (Face = 0) on every look.
-- Wardrobe review and render evidence: build/phases/15-mob-wardrobe-review.md. Render every new item on
-- the rig before committing it: catalog names and thumbnails do not show how a classic item looks here.
--
-- Hand-made pieces retained from the original outfits, 35 parts in total:
--   YardCustodian    HelmetGauge          1 part   brass dial at the right of the helmet brim
--   RelayMarshal     Paddle poles + discs 4 parts  semaphore paddles carried up the outside of each arm
--   SunwellRegent    Staff                1 part   two-ended staff held in the right hand (CastSocket tip)
--   BraceWarden      TowerShield*         6 parts  navy tower shield, amber bands, iron rim and boss, in front of the left arm
--   ButtressColossus TowerShield*L/R      12 parts the same shield on both arms, turned 17° outward (a shield wall)
--   MeridianSeer     Staff pole/collar/orb 3 parts orb staff in the right hand (CastSocket at the orb)
--   SealBearer       SealShield*          4 parts  marble disc, gold rim and ring, glowing seal boss, in front of the left arm
--   SpireSealkeeper  SealShield*          4 parts  the Bearer's seal shield (family piece)
-- Catalog arm shields (Shoulder) ride edge-on along the R6 arm and vanish head-on, so every shield here is hand-made.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Roster = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Enemies"):WaitForChild("Roster"))

local EnemyRigs = {}

type Item = { id: number, name: string, kind: string } -- kind: Shirt|Pants|Face|Hat|Hair|FaceAccessory|Neck|Shoulder|Front|Back|Waist

-- Hand-made piece, authored at mob scale in the carrying part's local space (front = −Z).
type Extra = {
	on: string,
	name: string,
	size: Vector3,
	at: CFrame,
	color: Color3,
	shape: string?,
	mat: Enum.Material?,
	tool: boolean?, -- held: excluded from height
	socket: Vector3?, -- CastSocket in this piece's local space
}

type Look = {
	skin: Color3,
	torso: Color3,
	arms: Color3,
	legs: Color3,
	stance: string, -- idle ready stance read by EnemyAnimator
	fixture: boolean?,
	items: { Item },
	extras: { Extra }?,
}

local V3, CF = Vector3.new, CFrame.new
local ANG = CFrame.Angles
local HALF_PI = math.pi / 2
local rgb = Color3.fromRGB

local function item(id: number, name: string, kind: string): Item
	return { id = id, name = name, kind = kind }
end

-- ── Shared catalog items ────────────────────────────────────────────────────────────────────────
local YARD_PANTS = item(16187151075, "work jeans", "Pants")
local BLACK_PANTS = item(5973081393, "Plain Black Pants", "Pants")
local RADIO_PACK = item(9240208744, "Tactical Radio Backpack", "Back")
local WELDING_MASK = item(10832141, "Welding Mask", "FaceAccessory")
local DARK_HORNS = item(17134038186, "Demon Horns (black)", "Hat")
local GAS_MASK = item(13582668018, "gas mask", "FaceAccessory")
local ARM_SHIELD_R = item(139775577845550, "Right Arm Shield (R6)", "Shoulder")
local ELBOW_PAD_L = item(18970779951, "Elbow-Pad Left Black [R6]", "Shoulder")
local STEEL_PLATE_SHIRT = item(1022323497, "Steel Plate Armor [+]", "Shirt")
local STEEL_PLATE_PANTS = item(1022323352, "Steel Plate Armor [-]", "Pants")
local WHITE_GOLD_SHIRT = item(5122533539, "White_Gold_Armor", "Shirt")
local WHITE_GOLD_PANTS = item(3711976410, "White Gold Armor", "Pants")

local C = {
	yellow = rgb(245, 205, 48),
	skin = rgb(234, 184, 146),
	pale = rgb(236, 226, 214),
	cream = rgb(234, 222, 190),
	navy = rgb(39, 52, 88),
	teal = rgb(40, 140, 136),
	orange = rgb(214, 132, 40),
	sand = rgb(214, 190, 140),
	rimeNavy = rgb(28, 36, 70),
	furnace = rgb(120, 40, 30),
	suit = rgb(232, 196, 40),
	uniform = rgb(30, 34, 60),
	black = rgb(27, 27, 30),
	olive = rgb(108, 112, 72),
	starNavy = rgb(30, 40, 110),
	astroSkin = rgb(70, 72, 100),
	brass = rgb(206, 160, 66),
	wood = rgb(120, 82, 50),
	signalRed = rgb(200, 50, 40),
	-- Zones 8–10, from the zone palettes in world-one-zones-5-10-design.md
	steel = rgb(128, 132, 138),
	iron = rgb(62, 59, 58), -- Bulwark iron 3E3B3A
	banner = rgb(46, 74, 122), -- Bulwark banner navy 2E4A7A
	amber = rgb(245, 192, 79), -- Bulwark amber F5C04F
	staffDark = rgb(60, 52, 84),
	orb = rgb(150, 122, 250), -- Meridian crystal B9A6FF, deepened so the Neon orb stays violet
	marble = rgb(233, 228, 236), -- Seal marble E9E4EC
	gold = rgb(216, 182, 92), -- Seal gold D8B65C
	sealGlow = rgb(246, 231, 168), -- Seal glow F6E7A8
}

-- Hand-made shields. Catalog arm shields (Shoulder) ride edge-on along the R6 arm and cannot be read head-on.
-- Bulwark tower shield in front of the arm: navy face, amber bands, iron rim and boss. `yaw` turns it outward.
local function towerShield(arm: string, side: string, yaw: number): { Extra }
	local at = CF(0, -0.5, -0.76) * ANG(0, yaw, 0)
	local metal = Enum.Material.Metal
	return {
		{ on = arm, name = "TowerShieldRim" .. side, size = V3(1.9, 3.0, 0.14), at = at * CF(0, 0, 0.05), color = C.iron, mat = metal },
		{ on = arm, name = "TowerShieldFace" .. side, size = V3(1.68, 2.78, 0.18), at = at, color = C.banner, mat = metal },
		{ on = arm, name = "TowerShieldBandTop" .. side, size = V3(1.7, 0.2, 0.22), at = at * CF(0, 0.96, 0), color = C.amber, mat = metal },
		{ on = arm, name = "TowerShieldBandLow" .. side, size = V3(1.7, 0.2, 0.22), at = at * CF(0, -0.96, 0), color = C.amber, mat = metal },
		{ on = arm, name = "TowerShieldBoss" .. side, size = V3(0.26, 0.76, 0.76), at = at * CF(0, 0, -0.1) * ANG(0, HALF_PI, 0), color = C.iron, shape = "Cyl", mat = metal },
		{ on = arm, name = "TowerShieldStud" .. side, size = V3(0.3, 0.3, 0.3), at = at * CF(0, 0, -0.14) * ANG(0, HALF_PI, 0), color = C.amber, shape = "Cyl", mat = metal },
	}
end

-- Seal shield in front of the left arm: marble disc, gold rim and ring, glowing seal boss.
local function sealShield(): { Extra }
	local at = CF(0, -0.35, -0.72) * ANG(0, HALF_PI, 0)
	return {
		{ on = "Left Arm", name = "SealShieldRim", size = V3(0.16, 2.1, 2.1), at = at, color = C.gold, shape = "Cyl", mat = Enum.Material.Metal },
		{ on = "Left Arm", name = "SealShieldFace", size = V3(0.2, 1.8, 1.8), at = at, color = C.marble, shape = "Cyl", mat = Enum.Material.Marble },
		{ on = "Left Arm", name = "SealShieldRing", size = V3(0.24, 1.05, 1.05), at = at, color = C.gold, shape = "Cyl", mat = Enum.Material.Metal },
		{ on = "Left Arm", name = "SealShieldBoss", size = V3(0.28, 0.6, 0.6), at = at, color = C.sealGlow, shape = "Cyl", mat = Enum.Material.Neon },
	}
end

local function join(a: { Extra }, b: { Extra }): { Extra }
	local t = table.clone(a)
	table.move(b, 1, #b, #t + 1, t)
	return t
end

-- ── Wardrobe ────────────────────────────────────────────────────────────────────────────────────
local LOOKS: { [string]: Look } = {}

-- Yard workers share the bare yellow face and arms and navy trousers; shirt colour, one arm piece
-- and the ready stance tell them apart with plates hidden.
LOOKS.Pusher = { -- bare cream torso, work jeans, tool belt, fists forward (head-on read)
	skin = C.yellow, torso = C.cream, arms = C.yellow, legs = C.navy, stance = "fists",
	items = { YARD_PANTS, item(12127743738, "Tool Belt", "Waist") },
}
LOOKS.Sweeper = { -- bare teal torso, one curved shield along the right arm (side-on read)
	skin = C.yellow, torso = C.teal, arms = C.yellow, legs = C.navy, stance = "crossLow",
	items = { YARD_PANTS, ARM_SHIELD_R },
}
LOOKS.Charger = { -- orange shirt, one white-and-gold right shoulder armour, left shoulder bare
	skin = C.yellow, torso = C.orange, arms = C.yellow, legs = C.navy, stance = "shoulderLead",
	items = { item(5962445924, "Plain Orange Shirt", "Shirt"), YARD_PANTS, item(108518329304807, "White Right Shoulder Gold Armor", "Shoulder") },
}
LOOKS.RelayScout = { -- forest ranger: green ranger shirt, fur-trimmed green hood, radio pack with aerial
	skin = C.skin, torso = C.olive, arms = C.olive, legs = C.black, stance = "tool",
	items = { item(6360872845, "Park Ranger [+]", "Shirt"), BLACK_PANTS, item(13514903848, "Forest Green Everest Hood", "Hat"), RADIO_PACK },
}
LOOKS.DuneSalvager = { -- desert scavenger: tan camo set, shemagh with goggles, dark diagonal bandolier
	skin = C.skin, torso = C.sand, arms = C.sand, legs = C.sand, stance = "tool",
	items = {
		item(10934858481, "Desert Camo [+]", "Shirt"), item(10934862919, "Desert Camo [-]", "Pants"),
		item(112084899010159, "White Desert Shemagh with goggles", "Hat"), item(135998813241011, "Bullet Belt Bandolier", "Front"),
	},
}
LOOKS.RimeAcolyte = { -- frost ninja: black-and-ice wrap, white-banded mask, katana across the back
	skin = C.pale, torso = C.black, arms = C.black, legs = C.black, stance = "bladeLead",
	items = {
		item(80040455660392, "Sovereign Ninja Warrior", "Shirt"), item(2652275639, "Ninja Pants", "Pants"),
		item(15945168307, "Ninja Mask", "FaceAccessory"), item(14312132070, "Katana", "Back"),
	},
}
LOOKS.VentStoker = { -- magma stoker: ember-patterned suit, small dark horns, face visible
	skin = C.skin, torso = C.furnace, arms = C.furnace, legs = C.furnace, stance = "fists",
	items = { item(9006527896, "magma", "Shirt"), item(6055970459, "Lava", "Pants"), DARK_HORNS },
}
LOOKS.FilterScavenger = { -- yellow hazmat suit and hood, respirator
	skin = C.skin, torso = C.suit, arms = C.suit, legs = C.suit, stance = "brace",
	items = {
		item(4780702963, "Yellow Hazmat [+]", "Shirt"), item(4780710402, "Yellow Hazmat [-]", "Pants"),
		item(6201721923, "Yellow Hazmat Hood", "Hat"), GAS_MASK,
	},
}
LOOKS.SurgeLineman = { -- storm lineman: dark electrician gear with yellow trim, yellow hard hat, blue bolt wings
	skin = C.pale, torso = C.uniform, arms = C.uniform, legs = C.black, stance = "fists",
	items = {
		item(13657212213, "Electrician Outfit (Top)", "Shirt"), BLACK_PANTS,
		item(12717297821, "Yellow Hard Hat", "Hat"), item(132794459079105, "Blue Lightning Bolt Wings", "Back"),
	},
}
-- Zones 8–10 (authored, owner decision 2026-11-28): earth to sky, one family per zone.
LOOKS.BraceWarden = { -- Bulwark fortress sentry: steel plate, great helm with a navy-and-amber crest, navy tower shield
	skin = C.skin, torso = C.steel, arms = C.steel, legs = C.steel, stance = "guard",
	items = {
		STEEL_PLATE_SHIRT, STEEL_PLATE_PANTS,
		item(7730749857, "Crusader Great Helm", "Hat"), item(16924876665, "Great Helmet Crest - Yellow & Blue Wings", "Hat"),
	},
	extras = towerShield("Left Arm", "", 0),
}
LOOKS.SightSurveyor = { -- Meridian astral cartographer: gold-star navy robe, starry hood, brass goggles, telescope at the belt
	skin = C.skin, torso = C.starNavy, arms = C.starNavy, legs = C.starNavy, stance = "tool",
	items = {
		item(12778695648, "Blue star robe", "Shirt"), item(12778697476, "Blue star robe", "Pants"),
		item(17187337578, "Starry blue wizard hood", "Hat"), item(82037176420601, "Steampunk Goggles", "FaceAccessory"),
		item(129570808902177, "Celestial Pirate Telescope&Compass", "Waist"),
	},
}
LOOKS.SealBearer = { -- Seal temple guard: white-and-gold plate, gold winged helm, white feathered wings, seal shield
	skin = C.skin, torso = C.marble, arms = C.marble, legs = C.marble, stance = "sealHold",
	items = {
		WHITE_GOLD_SHIRT, WHITE_GOLD_PANTS,
		item(97145346698984, "Golden Helm Gold Knight Helmet", "Hat"), item(6503401221, "White Feather Purity Wings", "Back"),
	},
	extras = sealShield(),
}

-- Guardians: same families, larger pieces, scaled to their Roster height.
LOOKS.YardCustodian = { -- worker family, hi-vis work shirt, white hard hat with gauge, two arm plates
	skin = C.yellow, torso = C.navy, arms = C.yellow, legs = C.navy, stance = "plates",
	items = { item(14044679440, "Construction-Worker", "Shirt"), YARD_PANTS, item(14449295729, "White Hard Hat", "Hat"), ARM_SHIELD_R, ELBOW_PAD_L },
	extras = {
		{ on = "Head", name = "HelmetGauge", size = V3(0.08, 0.4, 0.4), at = CF(0.62, 0.55, -0.8) * ANG(0, HALF_PI, 0), color = C.brass, shape = "Cyl", mat = Enum.Material.Metal },
	},
}
LOOKS.RelayMarshal = { -- Scout family's frontier marshal: ranger coat, campaign hat, lantern at the belt, two paddles
	skin = C.skin, torso = C.navy, arms = C.navy, legs = C.black, stance = "paddles",
	items = { item(5852884145, "Ranger Coat +", "Shirt"), BLACK_PANTS, item(13335289, "Ranger Hat", "Hat"), item(7747978279, "Lantern", "Waist") },
	extras = {
		{ on = "Right Arm", name = "PaddlePoleRight", size = V3(0.12, 2.6, 0.12), at = CF(0.62, 0.6, 0), color = C.brass, mat = Enum.Material.Metal },
		{ on = "Right Arm", name = "PaddleRight", size = V3(0.08, 0.7, 0.7), at = CF(0.62, 1.65, 0) * ANG(0, HALF_PI, 0), color = C.signalRed, shape = "Cyl", socket = V3(0, 0, 0) },
		{ on = "Left Arm", name = "PaddlePoleLeft", size = V3(0.12, 2.9, 0.12), at = CF(-0.62, 0.75, 0), color = C.brass, mat = Enum.Material.Metal },
		{ on = "Left Arm", name = "PaddleLeft", size = V3(0.08, 0.7, 0.7), at = CF(-0.62, 1.91, 0) * ANG(0, HALF_PI, 0), color = C.cream, shape = "Cyl" },
	},
}
LOOKS.SunwellRegent = { -- desert regent: gold vizier tunic, dark turban, gold-edged mantle, held two-ended staff
	skin = C.skin, torso = C.black, arms = C.black, legs = C.black, stance = "staff",
	items = {
		item(6444688342, "Sultan's vizier", "Shirt"), BLACK_PANTS,
		item(90774840131447, "Black Dynasty Turban", "Hat"), item(86849631699792, "White Gold eclipse royal mantle", "Back"),
	},
	extras = {
		{ on = "Right Arm", name = "Staff", size = V3(0.2, 4.0, 0.2), at = CF(0, -0.95, -0.62), color = C.wood, mat = Enum.Material.Wood, tool = true, socket = V3(0, -2.0, 0) },
	},
}
LOOKS.RimeAstronomer = { -- star-robed astronomer: dark face inside an ice hood, ringed collar
	skin = C.astroSkin, torso = C.starNavy, arms = C.starNavy, legs = C.starNavy, stance = "rings",
	items = { item(126820822734007, "Blue star classic wizard", "Shirt"), item(91513557647215, "Ice Blue Hood", "Hat"), item(80940561797422, "Sable Saturn Rings", "Neck") },
}
LOOKS.FurnaceWarden = { -- Stoker family: magma suit, dark horns, welding mask, dark cape trailing behind
	skin = C.skin, torso = C.furnace, arms = C.furnace, legs = C.furnace, stance = "fists",
	items = { item(4191579376, "Magma", "Shirt"), item(3227321825, "Lava", "Pants"), DARK_HORNS, WELDING_MASK, item(18323782791, "Dark Cape", "Back") },
}
LOOKS.PurgeOverseer = { -- toxic overseer: black hazmat suit, plague-doctor mask, oxygen tank behind the shoulders
	skin = C.skin, torso = C.black, arms = C.black, legs = C.black, stance = "hunch",
	items = {
		item(6567674418, "Black Hazmat [+]", "Shirt"), item(6567679802, "Black Hazmat [-]", "Pants"),
		item(117185842780767, "Plague Doctor (hooded)", "Hat"), item(4904336432, "Oxygen Tank", "Back"),
	},
}
LOOKS.GildedConductor = { -- dark gold-trimmed uniform, winged helmet (fins), gold visor
	skin = C.pale, torso = C.black, arms = C.black, legs = C.black, stance = "fists",
	items = { item(14572523828, "Black Uniform with Gold Adornments", "Shirt"), BLACK_PANTS, item(11453532, "Winged Helmet", "Hat"), item(134087261, "Gold Visor", "FaceAccessory") },
}
LOOKS.ButtressColossus = { -- Warden family siege knight: iron Dominus helm with amber eyes (rank), buttress pauldrons, two tower shields
	skin = C.skin, torso = C.steel, arms = C.steel, legs = C.steel, stance = "guard",
	items = {
		STEEL_PLATE_SHIRT, STEEL_PLATE_PANTS,
		item(121684262079074, "Dark Iron Dominus", "Hat"), item(15270630765, "2D Dominus Eyes - Gold (V2)", "Hat"),
		item(88918265972954, "Medieval Knight Pauldron - Left", "Shoulder"), item(75932208519397, "Medieval Knight Right Pauldron", "Shoulder"),
	},
	extras = join(towerShield("Left Arm", "L", 0.3), towerShield("Right Arm", "R", -0.3)),
}
LOOKS.MeridianSeer = { -- Surveyor family oracle: flowing starry robe, galaxy Dominus with its orbiting ring (rank), orb staff
	skin = C.skin, torso = C.starNavy, arms = C.starNavy, legs = C.starNavy, stance = "staff",
	items = {
		item(87322218698834, "Celestial Robe", "Shirt"), item(107721089816622, "Celestial Robe Bottom", "Pants"),
		item(92879723648080, "Galaxy Cartoony Dominus", "Hat"),
	},
	extras = {
		{ on = "Right Arm", name = "StaffPole", size = V3(0.2, 4.6, 0.2), at = CF(0, -0.3, -0.62), color = C.staffDark, mat = Enum.Material.Metal, tool = true },
		{ on = "Right Arm", name = "StaffCollar", size = V3(0.3, 0.46, 0.46), at = CF(0, 2.05, -0.62) * ANG(0, 0, HALF_PI), color = C.brass, shape = "Cyl", mat = Enum.Material.Metal, tool = true },
		{ on = "Right Arm", name = "StaffOrb", size = V3(0.8, 0.8, 0.8), at = CF(0, 2.6, -0.62), color = C.orb, shape = "Ball", mat = Enum.Material.Neon, tool = true, socket = V3(0, 0, 0) },
	},
}
LOOKS.SpireSealkeeper = { -- Seal family seraph: white-and-gold plate, radiant Dominus crown and halo (rank), six wings, seal shield
	skin = C.skin, torso = C.marble, arms = C.marble, legs = C.marble, stance = "sealHold",
	items = {
		WHITE_GOLD_SHIRT, WHITE_GOLD_PANTS,
		item(105882274117929, "Angel Dominus", "Hat"), item(16749115002, "Angelic Six Wings", "Back"),
		item(105692827289065, "Radiant Halo in gold", "Back"),
	},
	extras = sealShield(),
}

-- ── Build ───────────────────────────────────────────────────────────────────────────────────────
local HEAD_VISUAL = 1.25 -- R6 head mesh at scale 1.25 renders ~1.25 studs on each axis
local CATALOG_ATTEMPTS = 3
local FALLBACK_RETRY = 120 -- seconds before a fallback template retries the catalog
local MOB_SCALE_RANGE = 0.15 -- mobs may be rescaled at most ±15 % to land on their Roster height

local BODY_NAMES = {
	"Head", "LowerTorso", "UpperTorso",
	"RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
}
local ACCESSORY_PROP: { [string]: string } = {
	Hat = "HatAccessory",
	Hair = "HairAccessory",
	FaceAccessory = "FaceAccessory",
	Neck = "NeckAccessory",
	Shoulder = "ShouldersAccessory",
	Front = "FrontAccessory",
	Back = "BackAccessory",
	Waist = "WaistAccessory",
}

local function describe(look: Look): HumanoidDescription
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = look.skin
	desc.TorsoColor = look.torso
	desc.LeftArmColor, desc.RightArmColor = look.arms, look.arms
	desc.LeftLegColor, desc.RightLegColor = look.legs, look.legs
	local lists: { [string]: { string } } = {}
	for _, it in look.items do
		if it.kind == "Shirt" then
			desc.Shirt = it.id
		elseif it.kind == "Pants" then
			desc.Pants = it.id
		elseif it.kind == "Face" then
			desc.Face = it.id
		else
			local prop = ACCESSORY_PROP[it.kind]
			assert(prop, "EnemyRigs: unknown item kind " .. it.kind)
			lists[prop] = lists[prop] or {}
			table.insert(lists[prop], tostring(it.id))
		end
	end
	for prop, ids in lists do
		(desc :: any)[prop] = table.concat(ids, ",")
	end
	return desc
end

local function makePart(name: string, size: Vector3, cf: CFrame, color: Color3, shape: string?): BasePart
	local p = Instance.new("Part")
	if shape == "Cyl" then
		p.Shape = Enum.PartType.Cylinder
	elseif shape == "Ball" then
		p.Shape = Enum.PartType.Ball
	end
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

-- The offline template has the same pivots as a blocky R15. Keep each joint
-- on its driven part, as on the catalog rig. Positions are relative to the sole.
local function stockRig(look: Look): Model
	local model = Instance.new("Model")
	local root = makePart("HumanoidRootPart", V3(2, 2, 1), CF(0, 3, 0), look.torso)
	root.Parent = model
	local function limb(parent: BasePart, name: string, joint: string, size: Vector3, center: Vector3, pivot: Vector3, color: Color3)
		local part = makePart(name, size, CF(center), color)
		part.Parent = model
		local motor = Instance.new("Motor6D")
		motor.Name = joint
		motor.Part0, motor.Part1 = parent, part
		motor.C0 = parent.CFrame:ToObjectSpace(CF(pivot))
		motor.C1 = part.CFrame:ToObjectSpace(CF(pivot))
		motor.Parent = part
		return part
	end
	local hips = limb(root, "LowerTorso", "Root", V3(2, 0.5, 1), V3(0, 2.25, 0), V3(0, 2, 0), look.torso)
	local chest = limb(hips, "UpperTorso", "Waist", V3(2, 1.5, 1), V3(0, 3.25, 0), V3(0, 2.5, 0), look.torso)
	local head = limb(chest, "Head", "Neck", V3(2, 1, 1), V3(0, 4.5, 0), V3(0, 4, 0), look.skin)
	for _, side in { "Left", "Right" } do
		local x = if side == "Right" then 1.5 else -1.5
		local arm = limb(chest, side.."UpperArm", side.."Shoulder", V3(1, 0.9, 1), V3(x, 3.55, 0), V3(x, 3.7, 0), look.arms)
		local forearm = limb(arm, side.."LowerArm", side.."Elbow", V3(1, 0.7, 1), V3(x, 2.75, 0), V3(x, 3.1, 0), look.arms)
		limb(forearm, side.."Hand", side.."Wrist", V3(1, 0.4, 1), V3(x, 2.2, 0), V3(x, 2.4, 0), look.arms)
		x /= 3
		local thigh = limb(hips, side.."UpperLeg", side.."Hip", V3(1, 0.9, 1), V3(x, 1.55, 0), V3(x, 2, 0), look.legs)
		local shin = limb(thigh, side.."LowerLeg", side.."Knee", V3(1, 0.8, 1), V3(x, 0.7, 0), V3(x, 1.1, 0), look.legs)
		limb(shin, side.."Foot", side.."Ankle", V3(1, 0.3, 1), V3(x, 0.15, 0), V3(x, 0.3, 0), look.legs)
	end
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.one * HEAD_VISUAL
	mesh.Parent = head
	local face = Instance.new("Decal")
	face.Name = "face"
	face.Texture = "rbxasset://textures/face.png"
	face.Parent = head
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2
	humanoid.Parent = model
	return model
end

local warnedFallback = false

-- Catalog rig with retries; nil and the last error on failure.
local function catalogRig(look: Look): (Model?, string?)
	local desc = describe(look)
	local lastErr: string? = nil
	for attempt = 1, CATALOG_ATTEMPTS do
		local ok, result = pcall(function()
			return Players:CreateHumanoidModelFromDescriptionAsync(desc, Enum.HumanoidRigType.R15)
		end)
		if ok and typeof(result) == "Instance" and result:IsA("Model") then
			return result, nil
		end
		lastErr = tostring(result)
		if attempt < CATALOG_ATTEMPTS then
			task.wait(attempt)
		end
	end
	return nil, lastErr
end

local function costume(p: BasePart)
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p:SetAttribute("EnemyCostume", true)
	if p.Transparency > 0 and p.Transparency < 1 then
		p:SetAttribute("EnemyBaseTransparency", p.Transparency)
	end
end

type Entry = { part: BasePart, cls: string } -- cls: body | acc | tool

local function bounds(e: Entry, root: CFrame, scale: number): (Vector3, Vector3)
	local rel = root:ToObjectSpace(e.part.CFrame)
	local half = if e.cls == "body" and e.part.Name == "Head"
		then Vector3.one * (HEAD_VISUAL * scale / 2)
		else e.part.Size / 2
	local x, y, z = rel.XVector, rel.YVector, rel.ZVector
	local ext = V3(
		math.abs(x.X) * half.X + math.abs(y.X) * half.Y + math.abs(z.X) * half.Z,
		math.abs(x.Y) * half.X + math.abs(y.Y) * half.Y + math.abs(z.Y) * half.Z,
		math.abs(x.Z) * half.X + math.abs(y.Z) * half.Y + math.abs(z.Z) * half.Z
	)
	return rel.Position - ext, rel.Position + ext
end

-- Sole (lowest body point) and top (highest fixed piece, held pieces excluded) in root space.
local function measure(entries: { Entry }, root: CFrame, scale: number): (number, number)
	local top, sole = -math.huge, math.huge
	for _, e in entries do
		local lo, hi = bounds(e, root, scale)
		if e.cls ~= "tool" then
			top = math.max(top, hi.Y)
		end
		if e.cls == "body" then
			sole = math.min(sole, lo.Y)
		end
	end
	return top, sole
end

-- Accessory welds only solve inside Workspace, so a template held in ServerStorage keeps each
-- Handle wherever the asset was authored. Snap every Handle onto its body attachment before
-- measuring, scaling or building the hull and nameplate anchor.
local function snapAccessories(model: Model)
	local bodyAttachments: { [string]: Attachment } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Attachment") and d.Parent and d.Parent:IsA("BasePart") and not d:FindFirstAncestorOfClass("Accessory") then
			bodyAttachments[d.Name] = d
		end
	end
	for _, acc in model:GetChildren() do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				for _, a in handle:GetChildren() do
					local target = a:IsA("Attachment") and bodyAttachments[a.Name]
					if target then
						handle.CFrame = target.WorldCFrame * a.CFrame:Inverse()
						break
					end
				end
			end
		end
	end
end

local function round2(n: number): number
	return math.floor(n * 100 + 0.5) / 100
end

-- Apply the rig-template contract to a freshly created (catalog or fallback) R15 model.
local function finish(model: Model, key: string, look: Look, source: string): Model
	local template = Roster.Templates[key]
	model.Name = key
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, d in model:GetDescendants() do
		if d:IsA("BaseScript") or d:IsA("ModuleScript") then
			d:Destroy() -- generated Animate / Health scripts
		end
	end

	local hrp = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = model:FindFirstChild("Head") :: BasePart
	assert(hrp and head, "EnemyRigs: rig is missing HumanoidRootPart or Head")
	model.PrimaryPart = hrp
	model:PivotTo(CF(0, 3, 0)) -- upright, facing −Z
	snapAccessories(model)
	hrp.Transparency = 1
	hrp.CanCollide = false
	hrp.CanQuery = false
	hrp.CanTouch = false

	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	assert(humanoid, "EnemyRigs: rig is missing its Humanoid")
	assert(humanoid.RigType == Enum.HumanoidRigType.R15, "Expected R15 enemy")
	humanoid.AutomaticScalingEnabled = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = humanoid
	end

	local entries: { Entry } = {}
	local parts: { [string]: BasePart } = {}
	for _, name in BODY_NAMES do
		local p = model:FindFirstChild(name)
		assert(p and p:IsA("BasePart"), "EnemyRigs: rig is missing " .. name)
		parts[name] = p
		table.insert(entries, { part = p, cls = "body" })
	end
	for _, acc in model:GetChildren() do
		if acc:IsA("Accessory") then
			for _, d in acc:GetDescendants() do
				if d:IsA("BasePart") then
					costume(d)
					table.insert(entries, { part = d, cls = "acc" })
				end
			end
		end
	end

	local socketPart: BasePart?, socketPos: Vector3? = nil, nil
	for _, x in look.extras or {} do
		-- Preserve the authored whole-arm rest frame. Held sets move as a unit
		-- at the wrist, while the large strapped shields hinge at the elbow.
		local carrier, at = parts[x.on], x.at
		local side = string.match(x.on, "^(%a+) Arm$")
		if side then
			local upper, hand = parts[side .. "UpperArm"], parts[side .. "Hand"]
			carrier = if string.find(x.name, "Shield") then parts[side .. "LowerArm"] else hand
			local grip = CF(hand.Position + Vector3.yAxis * (1 - hand.Size.Y * 0.5))
			at = carrier.CFrame:ToObjectSpace(grip * upper.CFrame.Rotation * x.at)
		end
		local p = makePart(x.name, x.size, carrier.CFrame * at, x.color, x.shape)
		p.Material = x.mat or Enum.Material.SmoothPlastic
		costume(p)
		p:SetAttribute("EnemyHandMade", true)
		local w = Instance.new("Weld")
		w.Name = "CostumeWeld"
		w.Part0, w.Part1 = carrier, p
		w.C0 = at
		w.Parent = p
		p.Parent = model
		table.insert(entries, { part = p, cls = if x.tool then "tool" else "acc" })
		if x.socket and not socketPart then
			socketPart, socketPos = p, x.socket
		end
	end

	-- Land on the Roster height: guardians always, mobs within ±15 %.
	-- ScaleTo resizes the Head part and leaves its Head-type SpecialMesh.Scale alone; that mesh renders
	-- relative to the part size, so the head already scales with the body. Do not multiply mesh.Scale
	-- as well: doing so drew guardian heads 1.5–2.3× too large and buried their hats.
	local top0, sole0 = measure(entries, hrp.CFrame, 1)
	-- owner: double the dressed guardian, including its incoming hit hull. Outgoing
	-- casts use Roster move parts, never this scale or the costume's bounds.
	local height = template.height * (if template.guardian then 2 else 1)
	local scale = height / (top0 - sole0)
	if not template.guardian then
		scale = math.clamp(scale, 1 - MOB_SCALE_RANGE, 1 + MOB_SCALE_RANGE)
	end
	if math.abs(scale - 1) > 0.005 then
		model:ScaleTo(scale)
		snapAccessories(model)
	end

	-- Final bounds, hull (body only) and attachments, all after scaling.
	local root = hrp.CFrame
	local top, sole = measure(entries, root, scale)
	local lo, hi = V3(math.huge, math.huge, math.huge), V3(-math.huge, -math.huge, -math.huge)
	for _, e in entries do
		if e.cls == "body" then
			local a, b = bounds(e, root, scale)
			lo, hi = lo:Min(a), hi:Max(b)
		end
	end
	local centre = (lo + hi) / 2
	local hull = makePart("EnemyQueryHull", hi - lo, root * CF(centre), look.torso)
	hull.Transparency = 1
	hull.CanQuery = true
	hull.CanCollide = false
	hull.CanTouch = false
	hull.Massless = true
	hull.CastShadow = false
	local hullWeld = Instance.new("Weld")
	hullWeld.Name = "HullWeld"
	hullWeld.Part0, hullWeld.Part1 = hrp, hull
	hullWeld.C0 = CF(centre)
	hullWeld.Parent = hull
	hull.Parent = model

	local headRel = root:PointToObjectSpace(head.Position)
	local anchor = Instance.new("Attachment")
	anchor.Name = "NameplateAnchor"
	anchor.Position = head.CFrame:PointToObjectSpace(root:PointToWorldSpace(V3(headRel.X, top + 0.03 * template.plate.width, headRel.Z)))
	anchor.Parent = head

	local cast = Instance.new("Attachment")
	cast.Name = "CastSocket"
	cast.Position = if socketPos then socketPos * scale else V3(0, -parts.RightHand.Size.Y * 0.5, 0)
	cast.Parent = socketPart or parts.RightHand

	local ground = Instance.new("Attachment")
	ground.Name = "GroundFX"
	ground.Position = V3(0, sole, 0)
	ground.Parent = hrp

	humanoid.HipHeight = math.max(0, -sole - hrp.Size.Y * 0.5)
	local span = root:PointToObjectSpace(parts.RightUpperArm.Position).X - root:PointToObjectSpace(parts.LeftUpperArm.Position).X
	model:SetAttribute("EnemyTemplate", key)
	model:SetAttribute("EnemyHeight", round2(top - sole))
	model:SetAttribute("EnemyShoulderWidth", round2(span)) -- arm-centre span
	model:SetAttribute("EnemyBodyWidth", round2(hi.X - lo.X)) -- outer body width
	model:SetAttribute("EnemyRigScale", round2(scale))
	model:SetAttribute("EnemyStance", look.stance)
	model:SetAttribute("EnemyLeadSide", "Right")
	model:SetAttribute("EnemyRigSource", source)
	if look.fixture then
		model:SetAttribute("EnemyFixture", true)
	end
	return model
end

local cache: { [string]: Model } = {}
local fallbackAt: { [string]: number } = {}
local building: { [string]: boolean } = {}

local function buildTemplate(key: string, look: Look): Model
	local rig, err = catalogRig(look)
	if rig then
		local ok, result = pcall(finish, rig, key, look, "catalog")
		if ok then
			fallbackAt[key] = nil
			return result
		end
		err = tostring(result)
		rig:Destroy()
	end
	if not warnedFallback then
		warnedFallback = true
		warn(("EnemyRigs: catalog rig unavailable for %s (%s); using stock R15 fallbacks"):format(key, tostring(err)))
	end
	fallbackAt[key] = os.clock()
	return finish(stockRig(look), key, look, "fallback")
end

-- Returns a fresh clone of the dressed, scaled template for `templateKey`. Yields on first build.
function EnemyRigs.Build(templateKey: string): Model
	local look = LOOKS[templateKey]
	assert(look and Roster.Templates[templateKey], "EnemyRigs: unknown template " .. tostring(templateKey))
	while building[templateKey] do
		task.wait()
	end
	local cached = cache[templateKey]
	local failedAt = fallbackAt[templateKey]
	if not cached or (failedAt and os.clock() - failedAt > FALLBACK_RETRY) then
		building[templateKey] = true
		local ok, result = pcall(buildTemplate, templateKey, look)
		building[templateKey] = nil
		if not ok then
			error(result, 2)
		end
		if cached then
			cached:Destroy()
		end
		cached = result
		cache[templateKey] = result
	end
	return (cached :: Model):Clone()
end

-- Warm the template cache in parallel (optional; Build also builds on demand).
function EnemyRigs.Preload(keys: { string }?)
	for _, key in keys or EnemyRigs.Keys do
		task.spawn(EnemyRigs.Build, key)
	end
end

-- Roster order: six launch mobs, four launch guardians, then zones 5–10 mob/guardian pairs.
EnemyRigs.Keys = {
	"Pusher", "Sweeper", "Charger", "RelayScout", "DuneSalvager", "RimeAcolyte",
	"YardCustodian", "RelayMarshal", "SunwellRegent", "RimeAstronomer",
	"VentStoker", "FurnaceWarden", "FilterScavenger", "PurgeOverseer", "SurgeLineman", "GildedConductor",
	"BraceWarden", "ButtressColossus", "SightSurveyor", "MeridianSeer", "SealBearer", "SpireSealkeeper",
} :: { string }

-- Every catalog item, for audits and Studio checks: { key, id, name, kind }.
EnemyRigs.Catalog = {} :: { { key: string, id: number, name: string, kind: string } }
for _, key in EnemyRigs.Keys do
	for _, it in LOOKS[key].items do
		table.insert(EnemyRigs.Catalog, { key = key, id = it.id, name = it.name, kind = it.kind })
	end
end

for key in Roster.Templates do
	if not LOOKS[key] then
		warn("EnemyRigs: no wardrobe for template " .. key)
	end
end

return EnemyRigs
