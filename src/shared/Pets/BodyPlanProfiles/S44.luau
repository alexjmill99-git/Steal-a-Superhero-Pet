return {
	kind = "bird",
	note = "S44 Zenith common loon motion profile: low diving hull with crisp upright neck, alternating webbed-foot stride, level bill calls and tail brace.",
	lead_joint = "Head",
	cycle = {
		idle_s = 0.95,
		travel_s = 0.52,
	},
	walk = {
		airborne = false,
		takeoff_after_s = 99.0,
		takeoff_s = 0.4,
		land_s = 0.5,
		hover_height = 0.0,
		stride_deg = 20,
		foot_counter = 0.8,
		foot_curl_deg = -16,
		head_bob_deg = 6,
		tuck_leg_deg = -25,
		tuck_foot_deg = -20,
	},
	flap = {
		lift_deg = 4,
		lift_amp_deg = 8,
		sweep_deg = 4,
		sweep_amp_deg = 4,
		wrist_fold_deg = 6,
		wrist_amp_deg = 4,
		wrist_lag = 0.85,
		travel_pitch_deg = -4,
	},
	tail = {
		brace_deg = 10,
		tap_brace_deg = 6,
		flight_lift_deg = 6,
		steer_deg = 10,
	},
	turn = {
		style = "waterline carve",
		full_rate = 2.8,
		lean_deg = 10,
		head_lead_deg = 18,
		wing_bank_deg = 6,
	},
	idle_accent = {
		name = "collar scan",
		period_s = 5.8,
		delay_s = 2.0,
		duration_s = 1.5,
		pose = {
			NeckMid = { 6, 12, 0 },
			Head = { 4, 14, -4 },
			Body = { 2, 4, 0 },
		},
	},
	recovery = {
		body_drop = 0.05,
		breath_amp = 0.025,
		breath_period_s = 3.0,
		pose = {
			NeckMid = { -10, 0, 0 },
			Head = { -8, 0, 5 },
			Body = { -4, 0, 0 },
		},
	},
	casts = {
		S44WaterlineCall = {
			slot = 1,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "M1 Waterline call: draw neck back slightly, thrust level dagger bill forward",
			},
			windup = {
				Body = { 5, 0, 0 },
				NeckMid = { 14, 0, 0 },
				Head = { 10, 0, 0 },
			},
			follow = {
				Body = { -6, 0, 0 },
				NeckMid = { -18, 0, 0 },
				Head = { -14, 0, 0 },
			},
		},
		S44ZenithSounding = {
			slot = 2,
			lead = "NeckMid",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "E Zenith sounding: dip low then crane neck skyward for overhead echo",
			},
			windup = {
				Body = { -8, 0, 0 },
				NeckMid = { -16, 0, 0 },
				Head = { -10, 0, 0 },
			},
			follow = {
				Body = { 10, 0, 0 },
				NeckMid = { 22, 0, 0 },
				Head = { 18, 0, 0 },
			},
		},
		S44ShoreReply = {
			slot = 3,
			lead = "Head",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "F Shore reply: coil back along the lane, snap bill forward then draw back",
			},
			windup = {
				Body = { 8, -8, 0 },
				NeckMid = { 16, -6, 0 },
				Head = { 12, 6, 0 },
			},
			follow = {
				Body = { -10, 8, 0 },
				NeckMid = { -20, 6, 0 },
				Head = { -16, -6, 0 },
			},
		},
		S44SplitHorizon = {
			slot = 4,
			lead = "NeckMid",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "R Split horizon: compress neck then sweep bill wide across the horizon",
			},
			windup = {
				Body = { -6, 12, 5 },
				NeckMid = { -12, 10, 0 },
				Head = { -6, 12, 0 },
			},
			follow = {
				Body = { 8, -14, -5 },
				NeckMid = { 16, -12, 0 },
				Head = { 10, -14, 0 },
			},
		},
		S44StillwaterAnswer = {
			slot = 5,
			lead = "Body",
			socket = "CastOrigin",
			timing = {
				clock = "server",
				note = "Q Stillwater answer: steady hull crouch then tall resonant skyward call",
			},
			windup = {
				Body = { -10, 0, 0 },
				NeckMid = { -18, 0, 0 },
				Head = { -14, 0, 0 },
			},
			follow = {
				Body = { 12, 0, 0 },
				NeckMid = { 24, 0, 0 },
				Head = { 20, 0, 0 },
			},
		},
	},
	breath = {
		amp = 0.03,
		period_s = 3.0,
	},
	bob = {
		idle = 0.02,
		travel = 0.05,
	},
	drives = { "Body", "NeckMid", "Head", "WingL", "WingR", "WristL", "WristR", "LegL", "LegR", "FootL", "FootR", "TailFan", "Crest", "CrestTip" },
	rig = "ZenithRig",
}
