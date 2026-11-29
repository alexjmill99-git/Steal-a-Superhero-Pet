-- M1 combo strings for migrated kits. Each basic is a three- or four-beat string with a different
-- shape per beat and a finisher. A 0.9-second gap resets the string. Pets use the same string as filler.
-- Design: pet-ability-overhaul.md ("Mechanics", owner-approved 28 Nov).
local Combos = {}

Combos.RESET_GAP = 0.9 -- owner: approved starting value

-- Fields a beat may override on its row.
local BEAT_FIELDS = { "archetype", "footprint", "windup", "travel", "tail", "damage", "cooldown", "verbs", "movement", "hookOps", "tier", "reach", "residue" }

function Combos.New()
	return { beat = 0, rowId = nil, lastContactAt = -math.huge }
end

-- The gap is measured from the previous beat's first damaging frame to this press. A press during the
-- previous beat's wind-up continues the string. After the finisher the string starts again at beat 1.
function Combos.Next(state, row, now)
	local count = #row.beats
	local gap = now - state.lastContactAt
	if state.rowId ~= row.id or gap > Combos.RESET_GAP or state.beat >= count then
		state.beat = 1
	else
		state.beat += 1
	end
	state.rowId = row.id
	return state.beat, gap
end

function Combos.Commit(state, contactAt)
	state.lastContactAt = contactAt
end

-- The beat's values over the row's defaults. Non-M1 rows pass through unchanged.
function Combos.Resolve(row, beatIndex)
	local spec = {}
	for key, value in row do
		if key ~= "beats" then
			spec[key] = value
		end
	end
	if beatIndex and row.beats then
		local beat = row.beats[beatIndex]
		for _, key in BEAT_FIELDS do
			if beat[key] ~= nil then
				spec[key] = beat[key]
			end
		end
		spec.beat = beatIndex
		spec.beats = #row.beats
		spec.finisher = beat.finisher == true
		if beat.tier then
			spec.tier = beat.tier
		elseif not spec.finisher then
			spec.tier = "Light"
		end
	end
	return spec
end

return Combos
