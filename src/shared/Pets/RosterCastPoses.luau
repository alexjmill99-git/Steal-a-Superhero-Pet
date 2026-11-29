-- Degrees for the avatar shoulder. Native pet Motor6Ds use local joint transforms.
-- Each row gives the load and follow-through of the same anatomical stroke.
local Profiles = require(script.Parent.RosterCastProfiles)
local avatar, pet = {}, {}
local rad = math.rad

local function joint(pitch, yaw, roll, x, y, z)
	return CFrame.new(x or 0, y or 0, z or 0) * CFrame.Angles(rad(pitch), rad(yaw), rad(roll))
end

local function pose(id, shoulderLoad, shoulderReach, joints, extension, recovery)
	avatar[id] = { Vector3.new(table.unpack(shoulderLoad)), Vector3.new(table.unpack(shoulderReach)) }
	pet[id] = { joints = joints, extension = extension, recovery = recovery }
end

pose("WindKick", { 15, 50, 29 }, { 62, -65, -25 }, {
	HockR = { joint(31, 15, -8), joint(-43, -24, 22) },
}, 0.06, 0.19)
pose("SlipstreamDash", { -39, 29, 11 }, { 117, -14, -10 }, {
	HockR = { joint(43, 0, 12), joint(-62, 0, -7, 0, 0, -0.22) },
	Body = { joint(-8, 0, 12), joint(17, 0, -14, 0, 0, -0.30) },
}, 0.10, 0.31)
pose("Turnstile", { 54, -32, -14 }, { 84, 71, 22 }, {
	HockR = { joint(-28, 21, 9), joint(5, -46, -15) },
	Body = { joint(2, -18, 6), joint(-4, 33, 14) },
}, 0.12, 0.31)
pose("Overtake", { 115, 42, 29 }, { 56, -72, -25 }, {
	HockR = { joint(38, 27, 9), joint(-40, -45, 14) },
	Body = { joint(7, 20, -11), joint(-11, -37, 11) },
}, 0.12, 0.34)
pose("LastLap", { 36, -66, -25 }, { 125, 58, 34 }, {
	HockR = { joint(50, -21, -16), joint(-66, 42, 13, 0, 0.08, -0.14) },
	Body = { joint(-16, -24, 13), joint(5, 42, -24) },
}, 0.15, 0.43)

pose("MistDart", { 44, 23, 13 }, { 91, -16, -7 }, {
	TailBase = { joint(-15, -12, 0), joint(22, 16, -6) },
}, 0.07, 0.20)
pose("VaporCloak", { 42, -48, 30 }, { 98, 51, -34 }, {
	TailBase = { joint(-24, 0, 13), joint(29, -13, 0) },
	TailFanL = { joint(0, 17, -17), joint(13, -23, 21) },
	TailFanR = { joint(0, -17, 17), joint(13, 23, -21) },
}, 0.14, 0.37)
pose("CondensationTrap", { 110, 20, 26 }, { 32, -29, -10 }, {
	TailBase = { joint(-40, -7, 2), joint(40, 0, 4) },
}, 0.16, 0.35)
pose("TailwindInversion", { 92, -56, -11 }, { 40, 53, 22 }, {
	TailBase = { joint(19, 24, -18), joint(-28, -48, 18) },
	TailFanL = { joint(11, -23, 14), joint(-14, 21, -21) },
	TailFanR = { joint(-10, 26, -15), joint(10, -34, 15) },
}, 0.12, 0.34)
pose("ClosedWeather", { 137, 34, 17 }, { 13, -34, -30 }, {
	TailBase = { joint(-42, 11, 2), joint(49, -5, -4) },
	TailFanL = { joint(0, 18, -22), joint(19, -17, 15) },
	TailFanR = { joint(0, -18, 22), joint(19, 17, -15) },
}, 0.17, 0.47)

pose("ForkFlick", { 57, -23, 29 }, { 76, 26, -31 }, {
	TuningEarL = { joint(10, 16, -20), joint(-14, -20, 10) },
	TuningEarR = { joint(-7, -11, 12), joint(18, 21, -14) },
}, 0.065, 0.19)
pose("TremoloBurst", { 62, 27, 44 }, { 112, -37, -22 }, {
	TuningEarL = { joint(24, 17, -16), joint(-32, -27, 25) },
	TuningEarR = { joint(-19, -14, 22), joint(24, 32, -19) },
}, 0.12, 0.35)
pose("SilentInterval", { 69, -41, -22 }, { 55, 35, -10 }, {
	TuningEarL = { joint(-12, 38, 8), joint(23, -33, 22) },
	TuningEarR = { joint(-12, -38, -8), joint(23, 33, -22) },
}, 0.13, 0.38)
pose("Countertone", { -14, 39, 17 }, { 102, 29, -27 }, {
	TuningEarL = { joint(28, 27, -21), joint(-24, -32, 9) },
	TuningEarR = { joint(-16, 19, 16), joint(33, -30, 6) },
}, 0.10, 0.34)
pose("StandingChoir", { 31, 67, 41 }, { 111, -60, -37 }, {
	TuningEarL = { joint(-21, 34, -38), joint(25, -36, 28) },
	TuningEarR = { joint(17, -31, 39), joint(-29, 38, -20) },
	Head = { joint(-4, 12, -8), joint(11, -12, 9) },
}, 0.16, 0.44)

pose("PadSweep", { 17, -35, -19 }, { 67, 50, 32 }, {
	ForepadR = { joint(-12, 32, 31, 0, 0.18, 0.25), joint(30, -38, -25, 0, 0, -0.31) },
}, 0.07, 0.21)
pose("SwitchbackSpool", { 32, 68, 22 }, { 91, -71, -7 }, {
	ForepadR = { joint(-16, 23, -17, 0, 0.20, 0.11), joint(26, -43, 29, 0.13, 0.1, -0.32) },
	ForepadL = { joint(19, -11, -10), joint(-20, 37, -21) },
}, 0.12, 0.34)
pose("SwapPrint", { 44, -47, -37 }, { 84, 43, 26 }, {
	ForepadR = { joint(-19, -32, -20, -0.19, 0.22, 0.08), joint(22, 40, 17, 0.26, 0.10, -0.27) },
	ForepadL = { joint(13, 29, 26), joint(-26, -35, -14) },
}, 0.11, 0.29)
pose("UpsideStep", { 132, -8, 25 }, { 8, -30, -31 }, {
	ForepadR = { joint(-67, 3, 14, 0, 0.38, 0.02), joint(46, -11, -9, 0, -0.18, -0.36) },
	Head = { joint(-23, 0, 2), joint(23, -6, 1) },
}, 0.15, 0.34)
pose("FourCornerTransit", { 27, -64, -28 }, { 116, 53, 25 }, {
	ForepadR = { joint(-39, 23, 21, 0.18, 0.28, 0.29), joint(38, -31, -30, 0.27, 0, -0.51) },
	ForepadL = { joint(-31, -28, -19), joint(32, 34, 25, -0.18, 0.01, -0.31) },
}, 0.16, 0.46)

pose("RivetJab", { 11, 25, 23 }, { 102, -11, -11 }, {
	ForeplateR = { joint(-26, 8, -12, 0, 0, 0.22), joint(32, -10, 5, 0, 0.06, -0.29) },
}, 0.055, 0.23)
pose("PileDriverWave", { 132, 37, 43 }, { 39, -11, -12 }, {
	ForeplateR = { joint(-53, 6, 10, 0, 0.35, 0.16), joint(50, -10, -16, 0, -0.06, -0.34) },
	ShoulderShellR = { joint(-21, 17, 12), joint(31, -12, -16) },
}, 0.11, 0.39)
pose("CatchAndSet", { 52, 46, 5 }, { 74, -33, -35 }, {
	ForeplateR = { joint(-8, 43, 22, -0.18, 0.18, 0.01), joint(24, -31, -17, 0.17, 0, -0.21) },
	ForeplateL = { joint(-8, -43, -22, 0.18, 0.18, 0.01), joint(24, 31, 17, -0.17, 0, -0.21) },
}, 0.12, 0.36)
pose("ReversePeen", { 101, 19, 13 }, { 23, 42, 32 }, {
	ForeplateR = { joint(32, -16, 10, 0, 0.05, -0.26), joint(-35, 17, -6, 0, 0.07, 0.42) },
}, 0.15, 0.33)
pose("PressureVessel", { 50, 56, 43 }, { 108, -50, -33 }, {
	ShoulderShellR = { joint(-19, 33, 16), joint(29, -40, -31, 0.23, 0.13, -0.10) },
	ShoulderShellL = { joint(-19, -33, -16), joint(29, 40, 31, -0.23, 0.13, -0.10) },
	ForeplateR = { joint(-24, 0, 7), joint(29, 0, -12) },
}, 0.15, 0.45)

pose("FrostFang", { 22, 28, 14 }, { 91, -19, -8 }, {
	Head = { joint(-21, -11, 7), joint(23, 12, -7, 0, 0, -0.13) },
}, 0.065, 0.20)
pose("GlacierVeil", { 132, 25, 24 }, { 58, -7, -22 }, {
	Head = { joint(-37, 8, -8), joint(31, 3, 4, 0, 0.03, -0.10) },
}, 0.16, 0.38)
pose("ColdSink", { 81, -31, -18 }, { 27, 35, 26 }, {
	Head = { joint(18, 14, -8, 0, 0, -0.15), joint(-30, -21, 8, 0, 0.1, 0.19) },
}, 0.14, 0.35)
pose("WhiteBreath", { 43, 62, 10 }, { 84, -67, -26 }, {
	Head = { joint(-16, 31, 11), joint(18, -43, -8) },
}, 0.135, 0.31)
pose("HeatEclipse", { 40, 40, 36 }, { 128, -47, -23 }, {
	Head = { joint(28, -6, 4, 0, -0.08, 0.15), joint(-43, 12, -10, 0, 0.19, -0.12) },
	Body = { joint(6, 0, 0), joint(-9, 7, -8) },
}, 0.17, 0.47)

pose("StaticQuill", { 31, 23, 8 }, { 74, -26, -36 }, {
	QuillBankCore = { joint(-19, -8, 14), joint(31, 9, -15) },
}, 0.06, 0.22)
pose("ArcVolley", { 17, 47, 36 }, { 115, -16, -3 }, {
	QuillBankL = { joint(-39, 13, 22), joint(38, -14, -11) },
	QuillBankCore = { joint(-31, 2, 9), joint(51, -7, -9) },
	QuillBankR = { joint(-35, -11, -21), joint(44, 17, 14) },
}, 0.11, 0.32)
pose("InductionBed", { 121, -14, -36 }, { 34, 41, 21 }, {
	QuillBankL = { joint(24, -28, 22), joint(-33, 33, -15) },
	QuillBankR = { joint(-22, 25, -25), joint(23, -28, 19) },
	QuillBankCore = { joint(14, 0, 0), joint(-21, 0, 8) },
}, 0.13, 0.36)
pose("OpposedPoles", { 59, -53, -21 }, { 104, 54, 11 }, {
	QuillBankL = { joint(-13, 38, 29), joint(15, -36, -29) },
	QuillBankR = { joint(-13, -38, -29), joint(15, 36, 29) },
}, 0.15, 0.38)
pose("FaradayFan", { 99, 53, 35 }, { 120, -46, -22 }, {
	QuillBankL = { joint(-43, 16, 33), joint(42, -24, -20) },
	QuillBankCore = { joint(-33, -13, -3), joint(48, 10, 11) },
	QuillBankR = { joint(-43, -16, -33), joint(42, 24, 20) },
}, 0.14, 0.44)

pose("CheekPop", { 57, 31, 20 }, { 103, -31, -15 }, {
	CheekR = { joint(-8, 9, 7, 0.24, 0, 0), joint(14, -7, -6, -0.09, 0, -0.17) },
	Head = { joint(-6, 13, -4), joint(11, -9, 5) },
}, 0.07, 0.21)
pose("FogbankRoll", { 37, -18, 37 }, { 102, 48, -21 }, {
	CheekL = { joint(4, -16, -14, -0.24, 0.02, 0), joint(16, 16, 11, 0.03, 0, -0.19) },
	CheekR = { joint(-4, 19, 18, 0.17, 0.08, 0), joint(16, -12, -17, -0.08, 0, -0.21) },
}, 0.11, 0.36)
pose("FalseShore", { 75, 61, 20 }, { 51, -48, -39 }, {
	CheekL = { joint(-8, -12, -17, -0.16, 0, 0), joint(14, 35, 11, 0, 0.02, -0.26) },
	Head = { joint(5, 32, -7), joint(-9, -34, 9) },
}, 0.13, 0.34)
pose("DoubleExposure", { 60, -51, -16 }, { 93, 44, 23 }, {
	CheekL = { joint(-16, 27, -18, -0.24, 0.05, 0), joint(18, -22, 12, 0.1, 0, -0.19) },
	CheekR = { joint(16, -27, 18, 0.24, 0.05, 0), joint(-18, 22, -12, -0.1, 0, -0.19) },
}, 0.14, 0.39)
pose("HallOfDew", { 125, -37, -19 }, { 92, 36, 36 }, {
	Head = { joint(-26, -14, -3), joint(23, 20, 9) },
	CheekL = { joint(-13, 21, -15, -0.28, 0.07, 0), joint(14, -29, 22, 0.08, 0, -0.25) },
	CheekR = { joint(-13, -21, 15, 0.28, 0.07, 0), joint(14, 29, -22, -0.08, 0, -0.25) },
}, 0.18, 0.48)

pose("KeelShove", { 33, 29, 18 }, { 95, -34, -8 }, {
	Body = { joint(-13, 18, 9, 0, 0.14, 0.07), joint(19, -22, -12, 0, -0.12, -0.20) },
}, 0.07, 0.23)
pose("Bowbreaker", { 99, -27, 15 }, { 27, 42, -19 }, {
	Body = { joint(-26, -8, -5, 0, 0.26, 0), joint(27, 16, 5, 0, -0.23, -0.20) },
}, 0.13, 0.40)
pose("BilgeSurge", { 88, 36, 21 }, { 31, -4, -29 }, {
	Body = { joint(19, 4, 0, 0, -0.13, -0.12), joint(-25, -8, -4, 0, 0.18, 0.08) },
}, 0.14, 0.35)
pose("HullRoll", { 64, 60, 43 }, { 71, -63, -40 }, {
	Body = { joint(-5, 19, -32, 0.12, 0.14, 0), joint(7, -22, 34, -0.12, 0.12, 0) },
}, 0.16, 0.38)
pose("DryDock", { 108, 45, 40 }, { 30, -44, -35 }, {
	Body = { joint(-28, 9, -18, 0, 0.23, 0.22), joint(29, -15, 9, 0, -0.22, -0.20) },
	Head = { joint(-11, 6, 3), joint(17, -11, -2) },
}, 0.19, 0.51)

pose("ChiselTap", { 93, 13, 8 }, { 31, -17, -11 }, {
	Head = { joint(-27, 3, -2), joint(48, -2, 3, 0, -0.15, -0.18) },
}, 0.055, 0.21)
pose("HollowRoll", { 105, 34, 18 }, { 31, -46, -10 }, {
	Head = { joint(-32, 19, 4), joint(54, -19, -8, 0, -0.23, -0.14) },
	Body = { joint(-11, 4, 4), joint(16, -9, -6) },
}, 0.09, 0.33)
pose("SoundingBore", { 119, -26, -16 }, { 18, 13, 26 }, {
	Head = { joint(-32, -9, 4, 0, 0.12, 0), joint(67, 14, -6, 0, -0.22, -0.13) },
}, 0.115, 0.35)
pose("HeartwoodBeat", { 84, -61, -17 }, { 43, 47, 21 }, {
	Head = { joint(-26, -33, 12), joint(49, 31, -12, 0, -0.14, -0.16) },
}, 0.09, 0.38)
pose("FaultDrum", { 133, 35, 29 }, { 21, -30, -18 }, {
	Head = { joint(-38, 8, 5, 0, 0.18, 0), joint(67, -13, -8, 0, -0.27, -0.25) },
	Body = { joint(-18, 3, 6), joint(22, -8, -8) },
}, 0.12, 0.49)

-- Starter motion uses the rig-specific scores above. Later species use their
-- authored silhouette and choreography plus the real anatomical emitter.
-- Columns are shoulder pitch, yaw, roll at load and follow-through, then
-- native emitter pitch load and follow-through. Numeric move scores adjust
-- the physical lever, breadth and release weight without seeding from ID.
local gestures = {
	Blink = { 71, -23, 14, 104, 21, -13, -16, 38 },
	Bloom = { 54, 32, 28, 97, -33, -28, -23, 45 },
	Converge = { 76, -49, -25, 96, 20, 6, 26, -28 },
	Cross = { 36, 56, 32, 89, -52, -31, -17, 46 },
	Drop = { 133, 20, 18, 35, -28, -23, -37, 65 },
	Echo = { 51, -32, -25, 76, 33, 31, -19, 39 },
	Fracture = { 87, 19, 38, 52, -42, -18, -28, 37 },
	Inward = { 97, -56, 21, 43, 45, -24, 32, -26 },
	Launch = { -26, 31, 16, 118, -16, -9, -34, 52 },
	Layer = { 119, 23, -18, 50, -31, 29, -24, 50 },
	Leap = { 18, -30, -20, 130, 27, 23, -42, 52 },
	Occlude = { 116, -51, 19, 59, 42, -25, 28, -35 },
	Oppose = { 54, -67, -18, 86, 49, 28, -26, 44 },
	Orbit = { 63, 61, 19, 103, -42, -34, -23, 38 },
	Outward = { 36, 39, 31, 97, -43, -22, -27, 49 },
	Pause = { 116, 27, 22, 83, -31, -8, -32, 55 },
	Peel = { 82, 43, 19, 74, -50, -35, -13, 39 },
	Pitch = { 122, -33, -28, 58, 35, 17, -33, 48 },
	Pluck = { 57, 20, 37, 86, -21, -33, -24, 42 },
	Rake = { 38, 67, 19, 80, -62, -38, -17, 36 },
	Rebound = { 111, 31, -19, 27, 36, 24, 31, -47 },
	Return = { 95, 26, 9, 39, -46, -33, 29, -38 },
	Rise = { 35, 21, -30, 128, -26, 25, -39, 37 },
	Roll = { 81, 51, 36, 69, -47, -40, -21, 47 },
	Scatter = { 72, 37, 24, 112, -51, -20, -21, 35 },
	Shutter = { 52, -34, -27, 88, 41, 32, 31, -40 },
	Stagger = { 33, -39, 20, 104, 36, -29, -18, 43 },
	Stretch = { 65, 31, 25, 117, -19, -14, -32, 46 },
	Switch = { 55, 59, 38, 84, -57, -29, -28, 39 },
	Weave = { 44, -61, -31, 111, 53, 35, -22, 56 },
	Whip = { 16, 56, 28, 94, -62, -29, -37, 57 },
}

local function rosterPose(action, profile)
	local rig = profile.family
	local g = gestures[profile.choreography]
	local travel, breadth, lift = profile.depth - 2.6, profile.pieces - 6, profile.rise - 2
	avatar[action] = {
		Vector3.new(g[1] + lift * 4.0, g[2] + breadth * 1.8, g[3] + travel * 4.3),
		Vector3.new(g[4] + travel * 7.3, g[5] - breadth * 2.3, g[6] - lift * 1.7),
	}
	local impulse = g[8] > 0 and 1 or -1
	local limbTravel = math.clamp(0.11 + profile.depth * 0.045, 0.12, 0.32)
	local braceHeight = math.clamp(0.08 + profile.rise * 0.05, 0.09, 0.41)
	local active = {
		Emitter = {
			joint(g[7] * 0.32, g[2] * 0.18, g[3] * 0.23, 0, braceHeight * 0.29, limbTravel * 0.29),
			joint(g[8] * 0.36, g[5] * 0.24, g[6] * 0.28, 0, -braceHeight * 0.14, -limbTravel * 0.36 * impulse),
		},
		Body = {
			joint(g[7] * 0.22, g[2] * 0.11, g[3] * 0.31, 0, -braceHeight * 0.24, limbTravel * 0.31),
			joint(g[8] * 0.24, g[5] * 0.15, g[6] * 0.34, 0, braceHeight * 0.31, -limbTravel * 0.43 * impulse),
		},
	}
	active[rig.limb] = {
		joint(g[7] * 0.84, g[2] * 0.38, g[3] * 0.47, 0, braceHeight * 0.58, limbTravel * 0.67),
		joint(g[8] * 0.91, g[5] * 0.43, g[6] * 0.54, 0, -braceHeight * 0.26, -limbTravel * impulse),
	}
	if rig.paired then
		for _, i in ipairs({ -1, 1 }) do
			local side = if i == -1 then "L" else "R"
			active["Emitter" .. side] = {
				joint(g[7] * (0.18 + i * 0.05), g[2] * i * 0.14, g[3] * i * 0.33, 0, 0, limbTravel * 0.22),
				joint(g[8] * (0.29 - i * 0.05), g[5] * i * 0.16, g[6] * i * 0.41, 0, 0, -limbTravel * 0.30 * impulse),
			}
		end
		local mirrored = string.match(rig.limb, "^(%a+)R$")
		if mirrored then
			active[mirrored .. "L"] = {
				joint(g[7] * -0.31, g[2] * -0.28, g[3] * -0.36, 0, braceHeight * 0.24, limbTravel * 0.18),
				joint(g[8] * -0.26, g[5] * -0.31, g[6] * -0.39, 0, -braceHeight * 0.18, -limbTravel * 0.38 * impulse),
			}
		end
	end
	pet[action] = {
		joints = active,
		extension = 0.041 + 0.018 * profile.slot + 0.012 * profile.depth,
		recovery = 0.118 + 0.048 * profile.slot + 0.016 * profile.rise,
	}
end

for action, profile in pairs(Profiles.Actions) do
	rosterPose(action, profile)
end

return table.freeze({ Avatar = table.freeze(avatar), Pet = table.freeze(pet) })
