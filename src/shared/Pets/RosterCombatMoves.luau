-- S04–S13 production proposal. Names and maximum footprints follow the species
-- atlas, and distinct motion and beats follow pet-atlas/next-ten-ability-direction.md.
-- Timings, aim ranges, cooldowns and per-beat factors are proposed combat tuning.
-- Owner: MB1/E/F available at Lv 1, R at Lv 3 and Q at Lv 5 in this game.

local function fan(id, name, distance, delay, cooldown, damage)
	return {
		id = id,
		name = name,
		distance = distance,
		sector = 120,
		delay = delay,
		cooldown = cooldown,
		damage = damage,
	}
end

local function disc(id, name, radius, distance, delay, cooldown, damage)
	return {
		id = id,
		name = name,
		distance = distance,
		disc = radius,
		delay = delay,
		cooldown = cooldown,
		damage = damage,
	}
end

local function lane(id, name, width, length, delay, cooldown, damage, sweeps)
	return {
		id = id,
		name = name,
		distance = length,
		lane = width,
		delay = delay,
		cooldown = cooldown,
		damage = damage,
		sweeps = sweeps,
	}
end

local function beat(move, offsets, plantDelay, fixedCenter)
	move.beats = offsets
	move.plantDelay = plantDelay
	move.fixedCenter = fixedCenter
	return move
end

-- Sweep durations are in seconds. `after` is relative to release. Reusing a beat
-- number gives its two fronts one shared application per enemy (Opposed Poles).
local function sweep(motion, duration, after, number)
	return { motion = motion, duration = duration, after = after or 0, beat = number }
end

return {
	S04 = {
		Power = "Momentum banking",
		Priority = 4,
		Moves = {
			fan("WindKick", "Wind kick", 18, 0.12, 0.54, 0.98),
			lane("SlipstreamDash", "Slipstream dash", 18, 36, 0.24, 17, 1.65, {
				sweep("forward", 0.51),
				sweep("forward", 0.33, 0.18),
			}),
			beat(disc("Turnstile", "Turnstile", 14, 14, 0.23, 7.5, 1.75), { 0 }, 0.25, true),
			lane("Overtake", "Overtake", 20, 40, 0.32, 12, 1.25, {
				sweep("forward", 0.56),
				sweep("reverse", 0.56),
			}),
			beat(disc("LastLap", "Last lap", 20, 30, 0.37, 30, 4.4), { 0 }, 0.72),
		},
	},
	S05 = {
		Power = "Controllable vapor density",
		Priority = 5,
		Moves = {
			disc("MistDart", "Mist dart", 13, 25, 0.08, 0.65, 0.91),
			lane("VaporCloak", "Vapor cloak", 18, 36, 0.35, 20, 1.65, {
				sweep("forward", 0.82),
				sweep("forward", 0.72, 0.23),
			}),
			beat(disc("CondensationTrap", "Condensation trap", 15, 25, 0.20, 8, 1.95), { 0 }, 0.59),
			beat(fan("TailwindInversion", "Tailwind inversion", 20, 0.23, 12, 2.25), { 0 }, 0.36),
			beat(disc("ClosedWeather", "Closed weather", 21, 32, 0.47, 30, 1.55), { 0, 0.37, 0.81 }, 0.48),
		},
	},
	S06 = {
		Power = "Radar sense and acrobatics",
		Priority = 6,
		Moves = {
			fan("ForkFlick", "Ear flick", 18, 0.10, 0.58, 1.02),
			beat(disc("TremoloBurst", "Blind fury", 16, 34, 0.31, 18, 1.18), { 0, 0.24, 0.58 }, 0.32),
			beat(disc("SilentInterval", "Ricochet baton", 14, 25, 0.23, 7, 1.9), { 0 }, 0.51),
			lane("Countertone", "Sound map", 18, 36, 0.30, 11, 2.15, { sweep("forward", 0.57, 0.15) }),
			beat(disc("StandingChoir", "World on fire", 20, 34, 0.40, 30, 2.3), { 0, 0.47 }, 0.56),
		},
	},
	S07 = {
		Power = "Paired spatial transfers",
		Priority = 4,
		Moves = {
			fan("PadSweep", "Pad sweep", 18, 0.09, 0.52, 0.99),
			lane("SwitchbackSpool", "Switchback spool", 18, 36, 0.30, 18, 3.3, {
				sweep("firstHalf", 0.23, 0, 1),
				sweep("secondHalf", 0.24, 0.30, 1),
			}),
			beat(disc("SwapPrint", "Swap print", 14, 23, 0.21, 7, 1.8), { 0 }, 0.36),
			beat(disc("UpsideStep", "Upside step", 16, 25, 0.24, 11.5, 2.25), { 0 }, 0.42),
			beat(disc("FourCornerTransit", "Four-corner transit", 21, 31, 0.38, 30, 4.65), { 0 }, 0.68),
		},
	},
	S08 = {
		Power = "Impact absorption in riveted armor",
		Priority = 7,
		Moves = {
			fan("RivetJab", "Rivet jab", 18, 0.15, 0.62, 1.08),
			lane("PileDriverWave", "Pile-driver wave", 18, 36, 0.38, 20, 3.55, { sweep("forward", 0.57) }),
			beat(disc("CatchAndSet", "Catch and set", 14, 20, 0.27, 8.5, 1.85), { 0 }, 0.37),
			lane("ReversePeen", "Reverse peen", 16, 32, 0.24, 12, 2.4, { sweep("reverse", 0.52, 0.23) }),
			beat(disc("PressureVessel", "Pressure vessel", 21, 30, 0.46, 30, 4.8), { 0 }, 0.49),
		},
	},
	S09 = {
		Power = "Heat extraction",
		Priority = 1,
		Moves = {
			disc("FrostFang", "Frost fang", 13, 27, 0.11, 0.64, 0.97),
			beat(disc("GlacierVeil", "Glacier veil", 16, 33, 0.33, 19, 1.12), { 0, 0.29, 0.66 }, 0.36),
			lane("ColdSink", "Cold sink", 18, 36, 0.24, 8, 1.9, { sweep("reverse", 0.54, 0.14) }),
			beat(fan("WhiteBreath", "White breath", 20, 0.22, 12, 1.25), { 0, 0.34 }, 0.22),
			beat(disc("HeatEclipse", "Heat eclipse", 21, 34, 0.43, 30, 4.65), { 0 }, 0.61),
		},
	},
	S10 = {
		Power = "Electromagnetic quill induction",
		Priority = 2,
		Moves = {
			disc("StaticQuill", "Static quill", 13, 21, 0.08, 0.56, 1),
			lane("ArcVolley", "Arc volley", 18, 36, 0.28, 18, 3.35, { sweep("forward", 0.42) }),
			beat(disc("InductionBed", "Induction bed", 15, 24, 0.24, 8, 1.9), { 0 }, 0.31),
			lane("OpposedPoles", "Opposed poles", 20, 40, 0.32, 12, 2.35, {
				sweep("leftToCenter", 0.46, 0.19, 1),
				sweep("rightToCenter", 0.46, 0.19, 1),
			}),
			beat(disc("FaradayFan", "Faraday fan", 21, 34, 0.39, 30, 2.35), { 0, 0.42 }, 0.57),
		},
	},
	S11 = {
		Power = "Optical fog lenses",
		Priority = 5,
		Moves = {
			disc("CheekPop", "Cheek pop", 13, 24, 0.13, 0.62, 0.98),
			lane("FogbankRoll", "Fogbank roll", 18, 36, 0.34, 18, 3.4, { sweep("forward", 0.67) }),
			beat(fan("FalseShore", "False shore", 18, 0.22, 7.5, 1.8), { 0 }, 0.31),
			beat(disc("DoubleExposure", "Double exposure", 16, 27, 0.23, 12, 2.2), { 0 }, 0.44),
			beat(disc("HallOfDew", "Hall of dew", 20, 31, 0.41, 30, 4.55), { 0 }, 0.70),
		},
	},
	S12 = {
		Power = "Thrown shield",
		Priority = 3,
		Moves = {
			fan("KeelShove", "Shell bash", 18, 0.14, 0.59, 1.04),
			beat(disc("Bowbreaker", "Ricochet throw", 17, 28, 0.39, 20, 3.65), { 0 }, 0.41),
			lane("BilgeSurge", "Shell slide", 16, 32, 0.21, 8.5, 1.95, { sweep("reverse", 0.49, 0.36) }),
			lane("HullRoll", "Hold the line", 20, 40, 0.32, 12, 2.3, { sweep("lateral", 0.53, 0.18) }),
			beat(disc("DryDock", "Shell game", 21, 31, 0.44, 30, 4.7), { 0 }, 0.70),
		},
	},
	S13 = {
		Power = "Percussive vibration through solids",
		Priority = 6,
		Moves = {
			fan("ChiselTap", "Chisel tap", 18, 0.12, 0.55, 1.05),
			lane("HollowRoll", "Hollow roll", 18, 36, 0.30, 18, 1.13, {
				sweep("forward", 0.70),
				sweep("forward", 0.59, 0.14),
				sweep("forward", 0.47, 0.29),
			}),
			beat(disc("SoundingBore", "Sounding bore", 14, 24, 0.19, 7.5, 1.9), { 0 }, 0.49),
			beat(disc("HeartwoodBeat", "Heartwood beat", 16, 27, 0.29, 12, 2.25), { 0 }, 0.39),
			lane("FaultDrum", "Fault drum", 22, 44, 0.52, 30, 4.75, { sweep("forward", 0.88, 0.13) }),
		},
	},
}
