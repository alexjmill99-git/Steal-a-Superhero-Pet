-- S14–S58, L01–L18, F01. Each row authors the dominant physical silhouette,
-- choreography, number of pieces, rise in studs, and depth in studs. The
-- runtime clips those pieces against the authoritative lane or area footprint.
-- The original move descriptions and dimensions live in pet-atlas/designs.json.
local actions = {}
local species = {}

local function kit(id, limb, paired, dark, body, edge, moves)
	local family = {
		limb = limb,
		paired = paired,
		dark = dark,
		body = body,
		edge = edge,
	}
	species[id] = family
	for slot, move in ipairs(moves) do
		local name, silhouette, choreography, pieces, rise, depth = table.unpack(move)
		actions[id .. name] = {
			species = id,
			slot = slot,
			name = name,
			silhouette = silhouette,
			choreography = choreography,
			pieces = pieces,
			rise = rise,
			depth = depth,
			family = family,
		}
	end
end

-- Skyrush. Keep daylight in the airfoil curl before the long tail snaps.
kit("S14", "Tail", false, "174A4C", "72B5A8", "D6F5E0", {
	{ "VaneCut", "Foil", "Whip", 3, 1.24, 3.10 },
	{ "SilverSlipstream", "Ribbon", "Return", 5, 1.38, 3.62 },
	{ "SlingLoop", "Ribbon", "Orbit", 7, 1.83, 1.28 },
	{ "ElasticTurn", "Foil", "Oppose", 4, 2.15, 3.84 },
	{ "SnapSail", "Foil", "Pause", 5, 4.40, 4.35 },
})

-- Coilcrest. Physical light panes separate by pitch or rejoin on a chord.
kit("S15", "Crest", false, "572C37", "E28B5C", "FFF5A6", {
	{ "CrestSpark", "Prism", "Outward", 3, 1.31, 1.55 },
	{ "CoilDischarge", "Radiance", "Stagger", 4, 2.14, 1.53 },
	{ "PitchPrism", "Prism", "Pitch", 5, 3.86, 1.40 },
	{ "DaybreakChord", "Prism", "Converge", 3, 2.67, 2.08 },
	{ "Aftertone", "Radiance", "Blink", 7, 4.21, 0.94 },
})

-- Verdigris. The top skin rolls or breaks away to expose a separate face.
kit("S16", "FaceJaw", true, "3F4C48", "5B9D81", "E2BD8A", {
	{ "GillSpit", "Droplet", "Bloom", 4, 0.73, 1.40 },
	{ "PatinaTide", "Veil", "Peel", 5, 2.03, 2.66 },
	{ "VerdantFilm", "Slab", "Fracture", 6, 0.62, 1.29 },
	{ "TarnishReversal", "Facet", "Return", 5, 1.67, 2.55 },
	{ "CopperWinter", "Slab", "Layer", 8, 3.05, 2.36 },
})

-- Breakwater. Heavy panels retain the open throat before a rush seals it.
kit("S17", "Head", true, "14394B", "358B9C", "AAEFE5", {
	{ "TuskBrace", "Wall", "Whip", 4, 1.78, 2.71 },
	{ "BreakwaterRing", "Wall", "Inward", 7, 1.93, 1.48 },
	{ "Floodgate", "Door", "Shutter", 6, 3.08, 2.77 },
	{ "SurgeTank", "Mast", "Drop", 5, 4.64, 2.09 },
	{ "HarborMouth", "Wall", "Oppose", 7, 4.00, 3.56 },
})

-- Glassbolt. The scythes draw open space between reflections.
kit("S18", "ForeR", true, "593825", "D29D67", "FFF1B0", {
	{ "SickleSnap", "Facet", "Whip", 3, 1.57, 2.41 },
	{ "GlassCircuit", "Facet", "Switch", 5, 2.55, 4.07 },
	{ "CriticalAngle", "Facet", "Pitch", 5, 2.35, 2.63 },
	{ "DoubleBevel", "Facet", "Cross", 4, 1.96, 3.51 },
	{ "TotalReflection", "Prism", "Launch", 9, 3.51, 2.22 },
})

kit("S19", "Head", true, "263961", "75AEDB", "E0F7FF", {
	{ "LensShard", "Lens", "Bloom", 3, 1.28, 0.93 },
	{ "SnowFocus", "Lens", "Converge", 6, 2.83, 1.61 },
	{ "Defocus", "Prism", "Bloom", 5, 1.03, 2.28 },
	{ "ParallaxFrost", "Floe", "Cross", 6, 1.76, 3.09 },
	{ "DiopterField", "Lens", "Drop", 8, 4.73, 2.48 },
})

kit("S20", "Head", true, "303C54", "518DAC", "A5DFFD", {
	{ "RainStride", "Veil", "Rake", 6, 1.78, 1.73 },
	{ "MonsoonSpindle", "Spindle", "Roll", 7, 3.10, 3.32 },
	{ "CloudburstStep", "Droplet", "Drop", 7, 3.20, 2.34 },
	{ "CrossingSqualls", "Veil", "Cross", 8, 4.22, 2.08 },
	{ "SeasonBreak", "Wall", "Return", 9, 4.33, 3.89 },
})

kit("S21", "ForeR", true, "38252B", "9E635D", "FFB67A", {
	{ "BasaltJab", "Ledge", "Outward", 4, 0.95, 1.89 },
	{ "CragPress", "Ridge", "Rise", 7, 2.06, 3.64 },
	{ "LoadPoint", "Slab", "Fracture", 8, 2.18, 2.57 },
	{ "ShearBed", "Ledge", "Oppose", 7, 1.79, 4.08 },
	{ "MountainRelease", "Ledge", "Layer", 10, 3.37, 3.82 },
})

kit("S22", "HindR", true, "443565", "AD8862", "FFF2B9", {
	{ "RidgeScrape", "Arc", "Echo", 4, 1.18, 1.86 },
	{ "ClockworkPeal", "Bell", "Stagger", 6, 2.58, 1.73 },
	{ "SkippedBeat", "Ring", "Switch", 5, 1.84, 2.05 },
	{ "BorrowedSecond", "Mast", "Orbit", 5, 2.63, 2.43 },
	{ "MidnightBacklog", "Node", "Pause", 9, 4.13, 1.95 },
})

kit("S23", "FaceJaw", true, "33402F", "6BA26B", "E9F3AA", {
	{ "PodBead", "Stalk", "Rise", 5, 1.32, 0.85 },
	{ "CloudseedBank", "Stalk", "Stagger", 8, 2.72, 1.48 },
	{ "FloatingNursery", "Dome", "Bloom", 7, 4.11, 2.01 },
	{ "GerminationFront", "Stalk", "Bloom", 8, 3.19, 1.64 },
	{ "SeasonInABreath", "Dome", "Layer", 11, 5.17, 2.22 },
})

kit("S24", "WingR", true, "203D5D", "73B2CE", "E3FBFF", {
	{ "ShelfShard", "Floe", "Whip", 3, 0.86, 2.66 },
	{ "DriftShelf", "Floe", "Stagger", 7, 1.76, 3.91 },
	{ "ShelfBreak", "Floe", "Fracture", 6, 2.28, 2.19 },
	{ "CamberIce", "Floe", "Roll", 5, 2.05, 4.06 },
	{ "ContinentalDrift", "Floe", "Converge", 8, 3.31, 3.72 },
})

kit("S25", "ForeR", true, "272246", "875BB1", "FFDCFF", {
	{ "ThreadZap", "Lattice", "Outward", 5, 1.14, 1.81 },
	{ "StormLattice", "Lattice", "Pluck", 8, 2.02, 1.75 },
	{ "TripMesh", "Trellis", "Rise", 7, 3.20, 1.94 },
	{ "SlackLine", "Tether", "Inward", 9, 1.04, 2.65 },
	{ "CanopySnare", "Lattice", "Drop", 11, 5.17, 2.46 },
})

kit("S26", "HindR", true, "4F3A55", "B37A7D", "FFD7B0", {
	{ "TasselKick", "Foil", "Leap", 4, 1.94, 2.44 },
	{ "ZephyrVault", "Dome", "Leap", 5, 3.85, 2.88 },
	{ "DeadStop", "Horizon", "Pause", 6, 2.14, 1.69 },
	{ "HeelTransfer", "Foil", "Switch", 6, 2.61, 2.23 },
	{ "ZeroGravityHop", "Node", "Leap", 9, 5.36, 2.56 },
})

kit("S27", "Head", false, "273B53", "578AA8", "B6EEF3", {
	{ "BellNote", "Bell", "Outward", 4, 0.94, 1.49 },
	{ "SoundingBell", "Bell", "Rise", 7, 3.37, 2.33 },
	{ "BottomEcho", "Ridge", "Return", 6, 0.71, 3.10 },
	{ "DepthInterval", "Horizon", "Echo", 6, 3.02, 3.33 },
	{ "OceanFloor", "Ridge", "Layer", 10, 2.93, 3.41 },
})

kit("S28", "FaceJaw", false, "28213C", "65517E", "B0A2CF", {
	{ "SiphonDrop", "Droplet", "Drop", 5, 0.91, 1.68 },
	{ "BrineCurtain", "Shade", "Peel", 7, 3.43, 3.88 },
	{ "Undertint", "Tether", "Converge", 8, 1.69, 2.61 },
	{ "NegativeTide", "Veil", "Return", 7, 2.37, 2.75 },
	{ "MidnightMantle", "Shade", "Drop", 11, 6.00, 2.81 },
})

kit("S29", "ForeR", true, "334B71", "95BCD6", "F1FAFD", {
	{ "RimeRake", "Double", "Rake", 4, 1.79, 2.10 },
	{ "WhiteoutRake", "Double", "Cross", 8, 2.32, 2.87 },
	{ "FalseSpoor", "Trace", "Stagger", 7, 0.33, 2.06 },
	{ "TwinBlind", "Double", "Oppose", 7, 2.48, 2.52 },
	{ "VanishingPride", "Double", "Converge", 10, 3.34, 3.10 },
})

-- Downburst's eye stays clear until the vertical pressure cap drops.
kit("S30", "WingR", true, "314668", "699DC0", "D3EEFF", {
	{ "ElbowBrace", "Lobe", "Drop", 4, 1.99, 2.02 },
	{ "DownburstPress", "Mast", "Drop", 7, 5.63, 3.30 },
	{ "CeilingDrop", "Wall", "Drop", 8, 5.16, 2.62 },
	{ "PressureReversal", "Dome", "Rebound", 9, 4.62, 2.53 },
	{ "CollapsedSky", "Wall", "Layer", 11, 6.65, 3.84 },
})

kit("S31", "Tail", false, "213063", "627BBF", "C7F2FF", {
	{ "LanternSnap", "Node", "Blink", 3, 1.16, 1.04 },
	{ "BeaconRail", "Node", "Stagger", 8, 2.16, 1.76 },
	{ "BlackoutBlink", "Radiance", "Pause", 5, 2.53, 2.02 },
	{ "DoubleExposureFlash", "Trace", "Echo", 7, 2.47, 1.35 },
	{ "NightDisplay", "Node", "Scatter", 11, 5.39, 2.27 },
})

kit("S32", "ForeR", true, "51313C", "A3665D", "FFBF83", {
	{ "ShovelSlap", "Ridge", "Rake", 4, 0.93, 1.66 },
	{ "FaultShove", "Ridge", "Stagger", 7, 1.41, 2.97 },
	{ "BlindTunnel", "Ridge", "Rebound", 6, 1.63, 3.15 },
	{ "OffsetFault", "Ridge", "Oppose", 8, 2.08, 3.35 },
	{ "Epicenter", "Ridge", "Outward", 11, 3.62, 3.93 },
})

kit("S33", "Body", false, "293A42", "6C9283", "CEEBCC", {
	{ "ScuteDrive", "Slab", "Launch", 4, 1.32, 2.07 },
	{ "CairnCircle", "Ledge", "Orbit", 6, 2.38, 2.61 },
	{ "Counterweight", "Slab", "Pitch", 6, 2.15, 4.09 },
	{ "StackCollapse", "Ledge", "Drop", 7, 3.86, 2.72 },
	{ "UnbalancedOrbit", "Ledge", "Roll", 9, 4.17, 3.87 },
})

kit("S34", "Head", true, "303552", "619CB2", "C9FFF4", {
	{ "BeaconTap", "Mast", "Outward", 4, 1.49, 1.80 },
	{ "TwinMastArc", "Trellis", "Oppose", 7, 3.72, 3.18 },
	{ "SignalLoss", "Mast", "Inward", 5, 2.48, 1.49 },
	{ "BearingSweep", "Lobe", "Orbit", 6, 2.75, 2.51 },
	{ "BeaconArray", "Mast", "Cross", 8, 5.49, 3.09 },
})

kit("S35", "Head", true, "283B5B", "789FC5", "E7F7FC", {
	{ "DialChip", "Fragment", "Rake", 5, 1.23, 1.50 },
	{ "Snowclock", "Ring", "Orbit", 7, 2.24, 1.84 },
	{ "QuarterTurn", "Floe", "Pitch", 6, 1.91, 3.31 },
	{ "PausedWinter", "Floe", "Pause", 6, 2.91, 3.48 },
	{ "LastHour", "Ring", "Stagger", 10, 4.21, 2.87 },
})

kit("S36", "LegR", false, "55403C", "C1895F", "F4D193", {
	{ "SpurKick", "Ridge", "Whip", 3, 0.84, 1.93 },
	{ "SiroccoWheel", "Spindle", "Roll", 6, 2.71, 3.27 },
	{ "GranularSink", "Ledge", "Inward", 7, 1.52, 2.52 },
	{ "DuneExchange", "Lobe", "Oppose", 7, 1.67, 3.34 },
	{ "HourglassRun", "Veil", "Rebound", 10, 5.20, 2.33 },
})

kit("S37", "Head", false, "543E46", "A27564", "F5C78F", {
	{ "SpadeNudge", "Door", "Rise", 4, 1.56, 2.12 },
	{ "AtlasHeave", "Slab", "Roll", 7, 2.15, 3.74 },
	{ "FalseFloor", "Slab", "Pitch", 7, 1.68, 3.12 },
	{ "Cantilever", "Door", "Stagger", 6, 2.56, 3.39 },
	{ "ShoulderTheSky", "Trellis", "Drop", 10, 5.12, 3.68 },
})

kit("S38", "FaceJaw", true, "513D58", "B083A2", "FFE8F4", {
	{ "PendantTap", "Arc", "Whip", 3, 1.53, 1.74 },
	{ "ThreeChimePeal", "Bell", "Layer", 6, 3.37, 2.51 },
	{ "SilentBrush", "Ribbon", "Blink", 5, 2.06, 2.46 },
	{ "BellCrossing", "Lobe", "Cross", 7, 3.13, 3.21 },
	{ "CalligraphyOfSound", "Ribbon", "Orbit", 11, 4.24, 2.31 },
})

kit("S39", "FaceJaw", false, "30483F", "6EAD89", "DEF4BD", {
	{ "ReedSpit", "Stalk", "Bloom", 5, 1.48, 1.25 },
	{ "FenCurtain", "Stalk", "Rise", 7, 3.18, 2.06 },
	{ "FilterBed", "Stalk", "Rebound", 8, 2.58, 1.39 },
	{ "MarshFan", "Stalk", "Rake", 7, 2.01, 2.63 },
	{ "RisingFen", "Stalk", "Layer", 11, 4.53, 2.76 },
})

kit("S40", "Tail", false, "3A3254", "7E7FBB", "D9E6FF", {
	{ "VaneFlick", "Wake", "Whip", 3, 1.13, 2.67 },
	{ "CrosscutGale", "Wake", "Cross", 6, 2.63, 3.82 },
	{ "WakeCapture", "Vortex", "Inward", 7, 2.43, 2.12 },
	{ "RudderStall", "Foil", "Return", 5, 2.51, 2.70 },
	{ "WeavingSquall", "Ribbon", "Weave", 9, 3.84, 4.29 },
})

kit("S41", "FinR", true, "1E3C65", "6A8FC6", "C2F2FB", {
	{ "LobePress", "Lobe", "Roll", 4, 1.45, 2.66 },
	{ "MoontideBulwark", "Wall", "Inward", 8, 3.47, 2.64 },
	{ "NeapPull", "Wake", "Return", 6, 0.94, 4.18 },
	{ "TiltedTide", "Wall", "Pitch", 7, 3.12, 3.28 },
	{ "SpringTide", "Lobe", "Converge", 10, 4.51, 4.03 },
})

kit("S42", "Tail", true, "413455", "8F70AE", "F2D6F8", {
	{ "ForkSweep", "Tether", "Cross", 4, 1.77, 2.82 },
	{ "MeridianGyre", "Fold", "Return", 6, 2.79, 3.61 },
	{ "ShortLatitude", "Fold", "Converge", 5, 2.24, 2.53 },
	{ "CrossMeridian", "Fold", "Switch", 7, 2.61, 3.22 },
	{ "PoleShift", "Fold", "Orbit", 9, 4.26, 3.13 },
})

kit("S43", "ForeR", false, "281C36", "664B7B", "D7ACED", {
	{ "EclipseClaw", "Shade", "Whip", 3, 1.47, 2.70 },
	{ "CrescentFall", "Shade", "Echo", 7, 3.18, 3.00 },
	{ "UmbraEdge", "Shade", "Peel", 6, 2.12, 3.88 },
	{ "RingContact", "Ring", "Oppose", 8, 2.83, 2.34 },
	{ "Totality", "Dome", "Occlude", 10, 5.48, 2.27 },
})

kit("S44", "FaceJaw", false, "263847", "4F93AB", "BFEDEC", {
	{ "WaterlineCall", "Horizon", "Outward", 4, 0.71, 1.61 },
	{ "ZenithSounding", "Bell", "Echo", 7, 3.41, 2.57 },
	{ "ShoreReply", "Horizon", "Return", 6, 2.02, 3.47 },
	{ "SplitHorizon", "Horizon", "Layer", 6, 2.69, 2.66 },
	{ "StillwaterAnswer", "Arc", "Pause", 11, 4.73, 3.69 },
})

kit("S45", "FaceJaw", false, "25304E", "5377B6", "B4ECF7", {
	{ "NodeZap", "Trellis", "Stagger", 5, 1.36, 2.27 },
	{ "StarlaceRelay", "Lattice", "Pluck", 8, 2.59, 2.13 },
	{ "OpenCircuit", "Trellis", "Fracture", 6, 2.08, 2.65 },
	{ "ReversePolarity", "Mast", "Return", 7, 3.14, 3.24 },
	{ "ConstellationCircuit", "Lattice", "Switch", 10, 4.91, 2.67 },
})

kit("S46", "FaceJaw", true, "5A405D", "AD94C5", "D7FFE9", {
	{ "GillDew", "Droplet", "Bloom", 5, 1.35, 1.71 },
	{ "AuroraWash", "Veil", "Cross", 8, 3.21, 2.74 },
	{ "BleachedBand", "Radiance", "Rake", 5, 1.80, 2.37 },
	{ "SpectralMolt", "Prism", "Peel", 7, 3.58, 2.45 },
	{ "PolarDaylight", "Veil", "Converge", 11, 6.21, 2.56 },
})

-- Sunorbit. Displaced masses wind at visibly different radii.
kit("S47", "Head", false, "53363A", "B87A60", "FFE5A3", {
	{ "BrowJab", "Ledge", "Inward", 4, 1.27, 2.90 },
	{ "PerihelionSurge", "Spindle", "Launch", 7, 2.69, 4.25 },
	{ "AphelionBrake", "Ring", "Inward", 7, 2.36, 2.82 },
	{ "SlingshotBrow", "Foil", "Whip", 6, 2.98, 3.73 },
	{ "ThreeBodyPass", "Ledge", "Orbit", 9, 5.05, 3.94 },
})

kit("S48", "Tail", false, "2B4669", "7FB4CF", "DBF8FC", {
	{ "CometPaw", "Fragment", "Whip", 5, 1.53, 1.28 },
	{ "CometShower", "Fragment", "Drop", 8, 5.02, 2.36 },
	{ "LongTail", "Floe", "Stagger", 8, 1.39, 3.45 },
	{ "PerigeeSkip", "Floe", "Leap", 6, 2.94, 3.48 },
	{ "FallingTrail", "Fragment", "Layer", 11, 5.79, 2.76 },
})

kit("S49", "FaceJaw", false, "243C5E", "588CA9", "BCF4F0", {
	{ "JawPress", "Wall", "Launch", 4, 1.62, 2.77 },
	{ "HighwaterLine", "Horizon", "Rebound", 8, 4.45, 2.77 },
	{ "Spillway", "Wall", "Rake", 7, 2.80, 3.22 },
	{ "FloodMark", "Horizon", "Layer", 7, 3.89, 3.08 },
	{ "ReservoirBreach", "Slab", "Rebound", 10, 4.26, 4.94 },
})

kit("S50", "Head", true, "553D53", "AB806D", "FBE6B1", {
	{ "CrownNote", "Bell", "Outward", 5, 1.52, 2.01 },
	{ "SevenbellToll", "Bell", "Stagger", 7, 3.47, 1.79 },
	{ "PartialPeal", "Bell", "Return", 7, 2.44, 2.26 },
	{ "OvertoneLadder", "Bell", "Layer", 7, 3.93, 2.32 },
	{ "SeventhInterval", "Bell", "Pause", 12, 5.01, 2.61 },
})

kit("S51", "FaceJaw", true, "2E315A", "739F9B", "F6F5A0", {
	{ "FangSpark", "Trellis", "Cross", 4, 1.32, 1.77 },
	{ "CrownCircuit", "Trellis", "Launch", 7, 3.71, 3.24 },
	{ "CoilCapacitor", "Vortex", "Inward", 8, 2.43, 2.64 },
	{ "HoodShutter", "Trellis", "Shutter", 6, 3.14, 2.15 },
	{ "CrownedInduction", "Vortex", "Orbit", 11, 4.88, 2.85 },
})

kit("S52", "Head", false, "344159", "8DB0C8", "D6F0FF", {
	{ "TuskShard", "Fragment", "Orbit", 4, 1.32, 2.01 },
	{ "ArmillaryWinter", "Ring", "Cross", 7, 4.25, 2.84 },
	{ "Inclination", "Ring", "Pitch", 8, 2.92, 3.71 },
	{ "Precession", "Ring", "Roll", 8, 4.17, 3.02 },
	{ "GrandConjunction", "Ring", "Converge", 11, 5.97, 3.41 },
})

kit("S53", "Body", false, "4F3B61", "AA8DCA", "FFF2FD", {
	{ "BellDrop", "Droplet", "Fracture", 5, 1.38, 2.24 },
	{ "GlassrainBank", "Veil", "Fracture", 8, 3.65, 3.09 },
	{ "Anneal", "Facet", "Rebound", 7, 2.02, 3.17 },
	{ "ViscosityFall", "Veil", "Drop", 7, 4.23, 2.76 },
	{ "RainKiln", "Prism", "Layer", 11, 5.66, 3.15 },
})

kit("S54", "WingR", true, "364765", "7AADD3", "C9F1F9", {
	{ "PrimarySweep", "Wake", "Rise", 4, 1.66, 2.81 },
	{ "TyphoonTurn", "Wall", "Roll", 7, 3.61, 4.33 },
	{ "WindShear", "Foil", "Oppose", 7, 3.57, 3.52 },
	{ "DynamicSoar", "Wake", "Leap", 6, 4.21, 3.53 },
	{ "EyeCrossing", "Vortex", "Cross", 10, 5.22, 3.85 },
})

kit("S55", "ForeR", true, "383B51", "888B9E", "F5CE96", {
	{ "LodestarJab", "Slab", "Launch", 4, 1.67, 3.12 },
	{ "AnchorPress", "Ledge", "Converge", 6, 2.94, 4.31 },
	{ "IronFall", "Fragment", "Drop", 9, 4.87, 2.50 },
	{ "PoleSwap", "Trellis", "Return", 7, 2.85, 3.34 },
	{ "LoadBearing", "Lattice", "Rebound", 11, 6.28, 3.72 },
})

kit("S56", "ForeR", false, "2C2647", "625E91", "DBCBF1", {
	{ "FrostClaw", "Shade", "Echo", 4, 1.63, 2.41 },
	{ "LongnightFall", "Shade", "Drop", 8, 4.86, 2.91 },
	{ "StolenOutline", "Double", "Stretch", 7, 3.05, 4.53 },
	{ "NightDouble", "Double", "Return", 7, 2.69, 3.22 },
	{ "LongEclipse", "Dome", "Occlude", 11, 6.43, 3.01 },
})

kit("S57", "ForeR", false, "5A3A3D", "C5895F", "FFF1A7", {
	{ "Sunstep", "Radiance", "Outward", 4, 1.38, 2.02 },
	{ "SunwheelPeal", "Ring", "Stagger", 8, 2.90, 2.67 },
	{ "StrideExposure", "Trace", "Stagger", 8, 0.49, 2.94 },
	{ "GoldenCadence", "Radiance", "Echo", 7, 2.88, 2.78 },
	{ "NoonSprint", "Radiance", "Orbit", 11, 4.21, 3.14 },
})

kit("S58", "Crest", true, "444168", "9BAED0", "E3FBFF", {
	{ "CrownSweep", "Foil", "Rake", 4, 1.61, 2.89 },
	{ "KiteGyre", "Ribbon", "Converge", 6, 2.90, 3.66 },
	{ "TailRudder", "Vortex", "Roll", 7, 3.10, 2.70 },
	{ "FeatherVane", "Wake", "Cross", 7, 2.66, 3.45 },
	{ "SplitStorm", "Wall", "Oppose", 10, 4.90, 3.93 },
})

-- Limited collections. Their action keys stay scoped by species even when a
-- later move shares a catalog word such as Fracture, Drift or Sweep.
kit("L01", "FinR", true, "304752", "AB9361", "FFF4AE", {
	{ "SpineZap", "Trellis", "Stagger", 4, 1.72, 2.29 },
	{ "GildedTempest", "Trellis", "Cross", 7, 3.08, 3.64 },
	{ "BankReversal", "Trellis", "Rebound", 7, 3.80, 2.70 },
	{ "SpineRelay", "Trellis", "Stagger", 8, 3.36, 2.88 },
	{ "StormInversion", "Wall", "Roll", 11, 4.75, 4.14 },
})

kit("L02", "FinR", false, "22445B", "599EBC", "BDEEE3", {
	{ "BillSweep", "Wall", "Whip", 4, 1.46, 2.54 },
	{ "SquallSpindle", "Spindle", "Roll", 8, 3.62, 4.08 },
	{ "ReefTack", "Wake", "Return", 6, 2.15, 3.98 },
	{ "FullSail", "Foil", "Stagger", 7, 3.13, 3.47 },
	{ "BreakingReach", "Wall", "Weave", 10, 4.56, 4.12 },
})

kit("L03", "WingR", true, "374E69", "91BEC6", "E3FAF0", {
	{ "Stillfeather", "Wake", "Pause", 4, 1.52, 2.77 },
	{ "QuietSquall", "Fragment", "Drop", 7, 4.37, 2.09 },
	{ "ThermalTheft", "Prism", "Rebound", 7, 3.32, 3.18 },
	{ "HoverHush", "Floe", "Outward", 8, 3.86, 2.14 },
	{ "DeadCalm", "Veil", "Drop", 11, 6.38, 3.47 },
})

kit("L04", "FaceJaw", true, "523C47", "A98486", "FFCBAA", {
	{ "AshPouch", "Droplet", "Bloom", 5, 1.62, 2.06 },
	{ "BellowsBank", "Droplet", "Roll", 8, 2.48, 3.71 },
	{ "CinderRaft", "Ledge", "Fracture", 7, 1.85, 2.55 },
	{ "AshLift", "Veil", "Rise", 7, 4.07, 2.29 },
	{ "CalderaFoam", "Droplet", "Rebound", 11, 4.96, 3.04 },
})

kit("L05", "FaceJaw", false, "43334E", "A47169", "FDD2A5", {
	{ "ClapperPulse", "Bell", "Launch", 4, 1.61, 1.82 },
	{ "DuskToll", "Bell", "Echo", 7, 3.28, 2.63 },
	{ "BelfryReturn", "Bell", "Return", 6, 2.68, 3.44 },
	{ "MutedBronze", "Bell", "Rake", 6, 2.10, 2.86 },
	{ "NightCarillon", "Bell", "Shutter", 11, 4.83, 2.99 },
})

kit("L06", "Body", true, "49343C", "B47D61", "FFE1AA", {
	{ "TuskKnock", "Ledge", "Whip", 4, 1.46, 2.39 },
	{ "GiltRam", "Slab", "Fracture", 7, 2.51, 4.12 },
	{ "ShoulderCheck", "Slab", "Rebound", 7, 2.45, 3.01 },
	{ "LoadTransfer", "Slab", "Switch", 6, 2.65, 3.40 },
	{ "LastButtress", "Wall", "Pause", 10, 4.37, 4.56 },
})

kit("L07", "HindR", false, "594747", "AF9364", "FFDEA2", {
	{ "HarvestKick", "Stalk", "Whip", 4, 1.64, 1.87 },
	{ "ThreshingTurn", "Stalk", "Roll", 8, 2.84, 3.17 },
	{ "LodgedCrop", "Stalk", "Rebound", 8, 3.24, 1.78 },
	{ "SecondHarvest", "Stalk", "Return", 8, 2.70, 2.86 },
	{ "GoldenField", "Stalk", "Inward", 12, 4.65, 2.52 },
})

kit("L08", "Crest", false, "5A3E45", "D28662", "FFF5A4", {
	{ "CombSpark", "Radiance", "Stagger", 4, 1.67, 1.73 },
	{ "DawnPeal", "Horizon", "Rise", 7, 3.35, 2.49 },
	{ "DayLine", "Horizon", "Rise", 8, 3.48, 3.33 },
	{ "FirstLight", "Prism", "Bloom", 6, 2.88, 2.84 },
	{ "HighMorning", "Horizon", "Cross", 11, 5.68, 3.38 },
})

kit("L09", "FinR", true, "294661", "77AEC2", "E5FBF3", {
	{ "ChestBrace", "Floe", "Pitch", 4, 1.45, 2.38 },
	{ "FloePlate", "Floe", "Roll", 8, 2.75, 3.55 },
	{ "Underfloater", "Floe", "Rise", 7, 2.69, 4.23 },
	{ "IceRaftRoll", "Floe", "Oppose", 7, 3.46, 3.45 },
	{ "PackIceSwell", "Floe", "Rebound", 11, 4.24, 4.59 },
})

kit("L10", "Body", false, "304662", "7DA9CE", "E0F6FF", {
	{ "SleetPad", "Fragment", "Peel", 4, 1.24, 1.60 },
	{ "ShingleFall", "Floe", "Drop", 7, 4.54, 3.88 },
	{ "SlabRelease", "Floe", "Peel", 6, 1.36, 4.52 },
	{ "SecondCoat", "Floe", "Layer", 7, 2.94, 3.21 },
	{ "AvalancheMolt", "Fragment", "Layer", 11, 5.83, 3.16 },
})

kit("L11", "Crest", true, "483F61", "8297C1", "DAF7FF", {
	{ "LoopZap", "Trellis", "Rake", 5, 1.49, 1.89 },
	{ "IcewireRail", "Lattice", "Launch", 7, 2.94, 3.68 },
	{ "OpenChannel", "Ring", "Inward", 6, 2.82, 2.29 },
	{ "FrequencyHop", "Lattice", "Switch", 7, 3.57, 3.02 },
	{ "Wideband", "Trellis", "Weave", 11, 4.66, 3.20 },
})

kit("L12", "Head", false, "2C506A", "81B6CC", "E2F6FD", {
	{ "MelonNote", "Arc", "Drop", 4, 1.52, 2.26 },
	{ "IcebergSounding", "Bell", "Rebound", 7, 3.95, 2.44 },
	{ "SubsurfaceBounce", "Arc", "Rise", 7, 2.41, 3.60 },
	{ "FocalShift", "Bell", "Pitch", 6, 2.90, 3.40 },
	{ "DeepReturn", "Arc", "Cross", 11, 4.72, 3.42 },
})

kit("L13", "WingR", true, "2F385B", "8BADD1", "E6FAFC", {
	{ "GlassGaze", "Door", "Shutter", 4, 1.91, 2.70 },
	{ "WinterglassFall", "Door", "Drop", 8, 4.24, 3.02 },
	{ "ShutterSweep", "Door", "Pitch", 7, 2.91, 4.11 },
	{ "PolarAperture", "Door", "Layer", 7, 3.04, 3.47 },
	{ "FullOcclusion", "Door", "Occlude", 11, 6.36, 3.42 },
})

kit("L14", "Body", false, "513F50", "B48967", "F9E2A6", {
	{ "FoilBump", "Slab", "Pitch", 4, 1.54, 2.42 },
	{ "SunfoldPress", "Fold", "Stagger", 7, 2.14, 4.16 },
	{ "ReverseCrease", "Slab", "Rebound", 7, 2.19, 3.27 },
	{ "Concertina", "Fold", "Stretch", 7, 2.53, 4.19 },
	{ "UncreasedSun", "Fold", "Bloom", 11, 4.61, 3.89 },
})

kit("L15", "ForeR", true, "544753", "BB936D", "FFF0B4", {
	{ "AnkleCut", "Ribbon", "Whip", 4, 1.65, 2.74 },
	{ "TasselGale", "Ribbon", "Roll", 7, 2.33, 4.26 },
	{ "AirTread", "Trace", "Drop", 7, 2.35, 1.97 },
	{ "RibbonSwitch", "Ribbon", "Switch", 8, 2.72, 3.93 },
	{ "SunCircuit", "Ribbon", "Inward", 11, 4.13, 3.39 },
})

kit("L16", "WingR", true, "4E3D55", "BD996D", "FFF1A9", {
	{ "WingSpark", "Lattice", "Rake", 5, 1.67, 2.41 },
	{ "FourWingRelay", "Lattice", "Cross", 8, 2.94, 3.50 },
	{ "HoverFringe", "Lattice", "Inward", 8, 2.37, 2.73 },
	{ "BeatOffset", "Lattice", "Return", 7, 3.38, 3.17 },
	{ "SunfoilExposure", "Lattice", "Blink", 12, 5.32, 3.28 },
})

kit("L17", "Head", false, "50404D", "AA806B", "F5D49D", {
	{ "HornBrace", "Door", "Rise", 5, 2.10, 2.40 },
	{ "SunfoilBulwark", "Door", "Rake", 8, 3.58, 3.17 },
	{ "RampartRoll", "Door", "Roll", 8, 3.30, 3.83 },
	{ "GateSwing", "Door", "Oppose", 7, 3.36, 3.55 },
	{ "CitadelFold", "Door", "Inward", 12, 5.36, 3.90 },
})

kit("L18", "Body", true, "4D3856", "BC9175", "FFF0AC", {
	{ "TymbalNote", "Ridge", "Launch", 4, 1.55, 2.46 },
	{ "FoilChorus", "Trellis", "Cross", 8, 3.03, 3.34 },
	{ "SoundTrellis", "Trellis", "Rise", 8, 3.85, 3.59 },
	{ "ResonantRoof", "Trellis", "Drop", 8, 3.96, 3.45 },
	{ "ChoirVault", "Trellis", "Occlude", 12, 5.88, 3.87 },
})

kit("F01", "ForeR", true, "2F4B57", "67B09B", "DDF9DB", {
	{ "CoilJab", "Vortex", "Whip", 4, 1.72, 2.58 },
	{ "CyclonePress", "Vortex", "Roll", 8, 3.35, 4.36 },
	{ "EyePin", "Vortex", "Outward", 8, 2.93, 2.73 },
	{ "TorqueExchange", "Vortex", "Switch", 7, 3.19, 3.52 },
	{ "DoubleEyewall", "Vortex", "Oppose", 12, 5.66, 4.10 },
})

return table.freeze({ Actions = table.freeze(actions), Species = table.freeze(species) })
