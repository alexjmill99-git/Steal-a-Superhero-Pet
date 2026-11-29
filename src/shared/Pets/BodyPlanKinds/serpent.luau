-- BodyPlanPose motion kind 'serpent': function(p, state, input, add). Owner: claude-pilot-serpent-1129 (S45).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local tau = Core.tau
local rad = Core.rad
local offset = Core.offset
local accent = Core.accent
local finish = Core.finish
local castBody = Core.castBody

-- Serpent motion kind for BodyPlanPose (claude-pilot-serpent-1129, S45 Starlace, 29 Nov 2026).
--
-- Chain (confirmed on S45's Tripo serpentine rig, 29 Nov): p.wave.chain lists the body segments
-- fore -> aft: Spine1 (neck band, pivot at the neck), Spine2, Spine3, Spine4, TailBase, TailTip.
-- Body is a weightless hub at mid-body (Tripo Root's joint): parent of Head and Spine1, so its
-- small sway/lean/pitch rocks the whole eel. Head = Tripo Root's head vertices, pivot at the neck.
-- Optional: FinL/FinR (Tripo pectoral bones, parent Spine1) and a species Jaw region (parent Head;
-- negative pitch opens). The template decides the names; the motion only walks the list.
--
-- 1. Travelling body wave. Each segment bends sideways (local yaw) by a sine whose phase lags
--    one `lag` per segment, so the bend runs from the neck to the tail. Amplitude grows toward
--    the tail (`taper` = share of full amplitude at the first segment). Idle keeps a slow,
--    small standing wave; travel blends in the full swim wave.
-- 2. Stable head. The fore body sways with the wave and the head counter-yaws by `head_stab`
--    of that sway, so the jaw tip (CastOrigin) keeps aiming forward. The head bobs by
--    `pitch_deg` with the wave, strongest at idle. The chain itself never pitches: it hangs
--    from the neck, so a pitched fore segment would swing the whole aft body into the floor.
-- 3. Turns: the head leads into the turn; each segment then takes the turn bend through its
--    own low-pass with a longer time constant, so the curve travels down the body (head
--    first, tail last). Body leans (roll) a little into the turn.
-- 4. Casts: the wave and turn bend calm by `cast_calm` of the server-clock load/release so the
--    profile's windup/follow poses read cleanly; the head stays stable throughout.
-- 5. Optional bones: FinL/FinR (pectorals) scull at twice the wave rate; Jaw breathes open by
--    `jaw_breath_deg` at idle. Both are skipped unless listed in the profile's drives.
local function serpent(p, state, input, add)
	local w = p.wave or {}
	local chain = w.chain or {}
	local n = #chain
	local f, load, release, now, dt =
		input.travel, input.load, input.release, input.now, math.clamp(input.dt or 0, 0, 0.1)
	local cast = input.cast
	local calm = 1 - (w.cast_calm or 0.75) * math.max(load, release)
	local listen = math.sin(now * tau / ((p.breath and p.breath.period_s) or 2.6))
	local turn = math.clamp(state.turn / ((p.turn and p.turn.full_rate) or 3), -1, 1)
	local acc = accent(p, state, now, f < 0.15 and not cast)

	-- Amplitude (deg of local yaw per segment at the tail end) blends idle -> travel.
	local amp = ((w.idle_amp_deg or 5) * (1 - f) + (w.travel_amp_deg or 16) * f) * calm
	local lag = w.lag or 0.9 -- radians of phase per segment (about 1.1 body waves over 7 segments)
	local taper = w.taper or 0.45
	local pitchAmp = ((w.pitch_deg or 3) * (1 - 0.6 * f)) * calm
	local phase = state.phase

	-- Fore body: small sway in phase with the first segment, breath and a turn lean.
	local sway = (w.body_sway_deg or 4) * ((1 - f) * 0.5 + f) * calm * math.sin(phase + lag)
	local amp0 = (p.breath and p.breath.amp) or 0.02
	-- Hover heave (floating species, profile hover + bob): one rise and fall per wave cycle.
	local bob = p.bob or {}
	local heave = ((bob.idle or 0) * (1 - f) + (bob.travel or 0) * f) * calm * math.sin(phase + 0.5 * lag)
	local body = offset({ 0, amp0 * listen * calm + heave, 0 }) * castBody(cast, load, release)
	add("Body", body * CFrame.Angles(0, rad(sway), rad(-((p.turn and p.turn.lean_deg) or 6) * turn * (0.4 + 0.6 * f))))

	-- Head: counter the fore-body sway (stable aim), lead the turn, listen at idle.
	local stab = w.head_stab or 0.85
	local lead = ((p.turn and p.turn.head_lead_deg) or 14) * turn
	add(
		"Head",
		CFrame.Angles(
			rad(pitchAmp * math.sin(phase) + (w.head_listen_deg or 3) * listen * (1 - f)),
			rad(-sway * stab + lead),
			0
		)
	)

	-- Per-segment turn lag: segment i follows the turn with time constant tc0 + i*tcStep.
	state.serpentLag = state.serpentLag or {}
	local lagState = state.serpentLag
	local bend = ((p.turn and p.turn.body_bend_deg) or 10) * calm
	local tc0, tcStep = w.turn_tc_s or 0.08, w.turn_tc_step_s or 0.06
	for i, bone in chain do
		local t = (i - 1) / math.max(1, n - 1)
		local share = taper + (1 - taper) * t
		local yaw = amp * share * math.sin(phase - i * lag)
		local prev = lagState[i] or 0
		local k = if dt > 0 then math.min(1, dt / (tc0 + (i - 1) * tcStep)) else 0
		local lagged = prev + (turn - prev) * k
		lagState[i] = lagged
		-- Chain runs parent (fore) -> child (aft). Curving into a turn, each aft segment sits
		-- rotated away from the turn relative to the one ahead of it, so the local yaw is
		-- -bend * lagged turn. A steady turn settles into an even arc; a new turn reaches the
		-- neck first and the tail last.
		local curve = bend * lagged
		add(bone, CFrame.Angles(0, rad(yaw - curve), 0))
	end

	-- Optional pectorals: scull at twice the wave rate, wider at idle (holding station).
	if w.fin_amp_deg then
		local scull = w.fin_amp_deg * (1 - 0.5 * f) * calm * math.sin(phase * 2)
		add("FinL", CFrame.Angles(rad(scull), 0, rad(-(w.fin_spread_deg or 0))))
		add("FinR", CFrame.Angles(rad(scull), 0, rad(w.fin_spread_deg or 0)))
	end
	-- Optional jaw: breathes slightly open at idle (expression rule).
	if w.jaw_breath_deg then
		-- Negative pitch opens: the jaw tip sits at -Z ahead of its hinge.
		add("Jaw", CFrame.Angles(rad(-w.jaw_breath_deg * (0.5 + 0.5 * listen) * (1 - f) * calm), 0, 0))
	end

	finish(p, add, {
		listen = listen * calm,
		step = math.sin(phase),
		travel = f,
		idle = 1 - f,
		accent = acc,
	})
end

return serpent
