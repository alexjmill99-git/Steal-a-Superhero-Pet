-- Cast audio routing from world/audio/palettes.csv and species_palettes.csv.
-- Each phase returns names in the new SoundAssets bank. The preferred names switch on
-- as files arrive. Each fallback below is an explicit choice from that same bank.
local bank = require(script.Parent.Parent.SoundAssets)
local Palettes = {}

local function species(primary, secondary, tempo, e, f, r, q)
	return table.freeze({
		primary = primary,
		secondary = secondary,
		tempo = tempo,
		total = if e then table.freeze({ M1 = 0.65, E = e, F = f, R = r, Q = q }) else nil,
	})
end

local speciesById = table.freeze({
	F01 = species("BEAST", "BLADE", "Rapid", 1.9, 1.1, 1.6, 3.75), -- Razorlynx
	L01 = species("ELEC", "WATER", "Heavy", 1.5, 0.9, 1.35, 5.85), -- Stormray
	L02 = species("BLADE", "WATER", "Rapid", 1.65, 0.98, 2.0, 2.55), -- Rapierfin
	L03 = species("WIND", "TIME", "Heavy", 2.37, 1.35, 2.0, 3.0), -- Stillwind
	L04 = species("FIRE", "TOXIC", "Heavy", 1.75, 1.43, 1.65, 5.1), -- Ashbell
	L05 = species("SHADOW", "BEAST", "Standard", 2.15, 1.7, 1.7, 3.2), -- Duskfang
	L06 = species("METAL", "BELL", "Heavy", 1.65, 1.1, 1.8, 4.3), -- Belltusk
	L07 = species("PLANT", "BLADE", "Rapid", 1.65, 1.35, 1.35, 4.4), -- Reapjack
	L08 = species("FIRE", "WIND", "Heavy", 1.45, 0.93, 1.25, 3.9), -- Dawnpyre
	L09 = species("GAG", nil, "Rapid", 1.6, 1.26, 1.54, 4.5), -- Bigtop
	L10 = species("METAL", "EARTH", "Heavy", 2.1, 1.08, 1.8, 5.1), -- Steelcoat
	L11 = species("ELEC", "ICE", "Rapid", 2.25, 1.27, 1.43, 3.55), -- Icewire
	L12 = species("PSI", nil, "Standard", 1.66, 1.47, 1.49, 3.75), -- Melonmind
	L13 = species("GLASS", "PSI", "Heavy", 2.25, 1.05, 1.78, 3.25), -- Silverglass
	L14 = species("METAL", "LIGHT", "Rapid", 1.6, 1.03, 1.35, 3.4), -- Foilroll
	L15 = species("LIGHT", "SPEED", "Rapid", 1.6, 1.03, 1.38, 4.55), -- Sunstreak
	L16 = species("LIGHT", "WIND", "Rapid", 1.9, 4.08, 1.3, 3.3), -- Foilwing
	L17 = species("SHIELD", "EARTH", "Heavy", 1.83, 1.35, 1.63, 3.55), -- Sunbastion
	L18 = species("GOLD", nil, "Rapid", 1.89, 1.04, 1.44, 2.8), -- Goldchirr
	S01 = species("MECH", nil, "Standard", 2.09, 1.13, 1.75, 2.6), -- Springback
	S02 = species("SONIC", nil, "Standard", 2.15, 1.33, 1.35, 2.05), -- Echowing
	S03 = species("LIGHT", "GLASS", "Heavy", 2.55, 1.08, 1.55, 2.5), -- Prismhorn
	S04 = species("SPEED", "WIND", "Rapid", 1.72, 0.86, 1.56, 3.35), -- Zipjack
	S05 = species("TOXIC", "WIND", "Standard", 1.7, 1.37, 1.75, 3.9), -- Mistcloak
	S06 = species("SONIC", "SPEED", "Rapid", 1.9, 1.2, 1.6, 3.05), -- Fennecho
	S07 = species("PORTAL", nil, "Rapid", 2.7, 0.9, 1.35, 2.75), -- Switchstep
	S08 = species("METAL", "MECH", "Heavy", 1.65, 2.4, 1.5, 3.35), -- Rivetclaw
	S09 = species("ICE", nil, "Standard", 2.25, 0.77, 1.15, 3.75), -- Frostveil
	S10 = species("ELEC", "BLADE", "Standard", 1.55, 1.08, 1.26, 2.25), -- Voltquill
	S11 = species("PSI", "WATER", "Standard", 2.1, 1.04, 1.35, 3.0), -- Fogglass
	S12 = species("SHIELD", "METAL", "Standard", 1.55, 1.28, 2.0, 3.15), -- Shellsling
	S13 = species("EARTH", "SONIC", "Rapid", 1.4, 0.86, 1.33, 2.5), -- Haildrum
	S14 = species("MECH", "WIND", "Standard", 1.7, 1.06, 1.5, 3.45), -- Skyrush
	S15 = species("LIGHT", "BELL", "Rapid", 1.56, 1.12, 1.5, 2.6), -- Coilcrest
	S16 = species("TOXIC", "METAL", "Standard", 2.5, 1.36, 1.89, 3.5), -- Verdigris
	S17 = species("SHIELD", "WATER", "Heavy", 1.5, 0.9, 1.2, 2.65), -- Breakwater
	S18 = species("BLADE", "LIGHT", "Rapid", 1.2, 1.2, 1.53, 1.9), -- Glassbolt
	S19 = species("LIGHT", "ICE", "Heavy", 1.7, 0.95, 1.1, 2.7), -- Snowlens
	S20 = species("WATER", "ELEC", "Rapid", 1.95, 1.9, 1.78, 3.6), -- Rainlope
	S21 = species("EARTH", nil, "Heavy", 2.4, 1.25, 1.7, 3.7), -- Cragfist
	S22 = species("TIME", "BELL", "Standard", 1.45, 1.43, 2.4, 2.75), -- Clocktide
	S23 = species("PLANT", "WIND", "Heavy", 2.25, 1.75, 1.75, 2.75), -- Cloudseed
	S24 = species("COSMIC", "SPEED", "Standard", 2.35, 1.04, 1.44, 3.4), -- Starglide
	S25 = species("ELEC", "MECH", "Standard", 2.22, 1.15, 1.7, 4.15), -- Stormnet
	S26 = species("GRAV", "WIND", "Rapid", 1.9, 1.04, 1.63, 3.2), -- Zephyroo
	S27 = species("WATER", "BEAST", "Heavy", 2.25, 1.8, 2.15, 4.7), -- Deepcall
	S28 = species("WATER", "SHADOW", "Standard", 2.1, 1.8, 1.93, 3.4), -- Inkwake
	S29 = species("ICE", "SHADOW", "Rapid", 1.65, 1.05, 1.43, 2.5), -- Whiteout
	S30 = species("METAL", "WIND", "Heavy", 2.4, 1.04, 1.36, 3.4), -- Macewing
	S31 = species("FIRE", "LIGHT", "Standard", 1.7, 0.99, 1.43, 2.65), -- Blueflash
	S32 = species("EARTH", nil, "Standard", 1.95, 1.35, 1.71, 3.6), -- Faultline
	S33 = species("EARTH", "PSI", "Heavy", 1.35, 1.22, 2.0, 3.05), -- Cairnshell
	S34 = species("ARROW", "GAG", "Standard", 2.0, 1.35, 1.55, 3.95), -- Bowhorn
	S36 = species("SAND", "WIND", "Rapid", 1.95, 1.35, 1.75, 3.18), -- Sirocco
	S37 = species("EARTH", "METAL", "Heavy", 1.9, 1.15, 1.5, 2.6), -- Atlasback
	S38 = species("BELL", "BLADE", "Standard", 1.72, 1.32, 1.43, 5.0), -- Chimecrest
	S39 = species("SPEED", "WIND", "Standard", 1.79, 1.28, 1.6, 3.55), -- Jadestance
	S40 = species("BEAST", "EARTH", "Rapid", 2.0, 1.85, 1.48, 3.1), -- Shifttail
	S41 = species("SHADOW", "GLASS", "Heavy", 2.0, 1.65, 1.85, 4.95), -- Moonphase
	S42 = species("PORTAL", "WIND", "Rapid", 1.67, 1.0, 1.33, 3.25), -- Meridart
	S43 = species("SHADOW", "LIGHT", "Rapid", 2.14, 1.16, 2.06, 4.1), -- Eclipsa
	S44 = species("LIGHT", "ICE", "Standard", 1.6, 1.0, 2.1, 3.6), -- Zenith
	S45 = species("ELEC", "COSMIC", "Rapid", 1.9, 1.27, 1.67, 3.3), -- Starlace
	S46 = species("PLANT", "WATER", "Standard", 2.15, 1.35, 3.15, 3.75), -- Mendgill
	S47 = species("GRAV", "COSMIC", "Heavy", 1.5, 1.25, 1.3, 4.5), -- Sunorbit
	S48 = species("ROCKET", "FIRE", "Rapid", 1.6, 1.87, 1.94, 4.05), -- Cometrail
	S49 = species("BEAST", "EARTH", "Heavy", 1.7, 2.35, 2.5, 3.1), -- Wrathjaw
	S50 = species("ELEC", "METAL", "Heavy", 1.2, 0.98, 1.25, 3.05), -- Sevenbell
	S51 = species("PSI", "BEAST", "Heavy", 2.0, 1.55, 1.85, 3.3), -- Crownfang
	S52 = species("ICE", "GRAV", "Heavy", 2.0, 0.95, 1.4, 4.2), -- Orbithorn
	S53 = species("SHADOW", "BELL", "Rapid", 1.95, 1.0, 1.45, 2.7), -- Clearbell
	S54 = species("WIND", nil, "Heavy", 1.8, 1.2, 1.6, 2.85), -- Typhoon
	S55 = species("METAL", "GRAV", "Heavy", 1.75, 1.25, 1.55, 3.85), -- Lodestar
	S56 = species("SHADOW", "ICE", "Heavy", 1.7, 0.9, 1.41, 3.62), -- Longnight
	S57 = species("ELEC", "SPEED", "Rapid", 2.4, 1.3, 1.57, 3.3), -- Sunwheel
	S58 = species("ROCKET", "MECH", "Standard", 2.3, 1.23, 1.85, 4.7), -- Dronecrown
	P01 = species("COSMIC", "GRAV", "Heavy", 2.75, 1.32, 1.6, 4.25), -- Quasar Red Panda
	P02 = species("ARROW", "METAL", "Standard", 2.3, 1.5, 1.85, 4.1), -- Spearwing Gyrfalcon
	E01 = species("FIRE", "SHADOW", "Heavy", 2.05, 1.35, 1.55, 3.85), -- Hollowhoof
	E02 = species("MECH", "EARTH", "Standard", 2.3, 1.4, 1.8, 4.15), -- Brickwright Beaver
	E03 = species("ELEC", "COSMIC", "Rapid", 2.1, 1.27, 1.8, 5), -- Fission Newt
	E04 = species("BEAST", "SHADOW", "Heavy", 2.43, 1.45, 1.9, 4.05), -- Fracture Hound
	E05 = species("SHADOW", "PORTAL", "Standard", 2.3, 1.4, 1.9, 4.05), -- Nullcrow
	E06 = species("GAG", "FIRE", "Rapid", 2.03, 1.15, 1.46, 4.22), -- Cindermimic
})

-- The theme name supplies the preferred Palette<Theme>Charge, Release and ImpactTail.
-- These three fallback columns use the same phase order. SPEED has no themed riser.
local function theme(name, charge, release, impact)
	return table.freeze({ name = name, Charge = charge, Release = release, ImpactTail = impact })
end

local themes = table.freeze({
	ELEC = theme("Elec", "AvatarE", "EnemyStrikeZone7", "PaletteElecCharge"),
	FIRE = theme("Fire", "PaletteToxicRelease", "PaletteSpeedExtra", "PaletteFireImpactTail"),
	ICE = theme("Ice", "PaletteGlassCharge", "PaletteIceRelease", "PaletteIceImpactTail"),
	SONIC = theme("Sonic", "PaletteBellCharge", "PetCall", "PaletteBellImpactTail"),
	WIND = theme("Wind", "PaletteSandRelease", "PetFlap", "PaletteSpeedImpactTail"),
	EARTH = theme("Earth", "PetStepHeavy", "EnemyStrikeZone1", "PaletteEarthImpactTail"),
	WATER = theme("Water", "PaletteToxicRelease", "EnemyStrikeZone6", "PalettePortalImpactTail"),
	LIGHT = theme("Light", "PaletteLightCharge", "EnemyStrikeZone9", "ShrineUnlock"),
	SHADOW = theme("Shadow", "PaletteShadowExtra", "PortalWhoosh", "PaletteShadowExtra"),
	PSI = theme("Psi", "PalettePortalCharge", "PaletteCosmicRelease", "PalettePortalImpactTail"),
	METAL = theme("Metal", "PaletteMetalCharge", "PaletteMetalRelease", "PaletteMetalImpactTail"),
	BLADE = theme("Blade", "PaletteMetalCharge", "EnemyStrikeZone2", "EnemyStrikeZone8"),
	TIME = theme("Time", "RespawnPlateTick", "PalettePortalRelease", "PaletteMechImpactTail"),
	PLANT = theme("Plant", "FootGrass", "FootGrass", "PaletteEarthImpactTail"),
	SAND = theme("Sand", "PaletteSandCharge", "PaletteSandRelease", "EnemyStrikeZone3"),
	COSMIC = theme("Cosmic", "PalettePortalCharge", "PaletteCosmicRelease", "PaletteLightCharge"),
	TOXIC = theme("Toxic", "EnemyStrikeZone6", "PaletteToxicRelease", "EnemyStrikeZone6"),
	SPEED = theme("Speed", nil, "AvatarM1", "PaletteSpeedImpactTail"),
	GAG = theme("Gag", "PaletteCosmicRelease", "PaletteGagExtra", "PaletteGagExtra"),
	GOLD = theme("Gold", "PaletteMechImpactTail", "PaletteBellRelease", "PaletteGoldImpactTail"),
	BEAST = theme("Beast", "PaletteBeastImpactTail", "AvatarM1", "PaletteBeastImpactTail"),
	PORTAL = theme("Portal", "PalettePortalCharge", "PalettePortalRelease", "PalettePortalImpactTail"),
	GRAV = theme("Grav", "GateRuneLoop", "PalettePortalRelease", "PaletteBellImpactTail"),
	MECH = theme("Mech", "EnemyWindup", "PaletteCosmicRelease", "PaletteMechImpactTail"),
	BELL = theme("Bell", "PaletteBellCharge", "PaletteBellRelease", "PaletteBellImpactTail"),
	ROCKET = theme("Rocket", "PaletteToxicRelease", "PaletteSpeedExtra", "PaletteFireImpactTail"),
	GLASS = theme("Glass", "PaletteGlassCharge", "EnemyStrikeZone9", "PaletteIceImpactTail"),
	SHIELD = theme("Shield", "PalettePortalCharge", "PaletteShieldRelease", "PaletteEarthImpactTail"),
	ARROW = theme("Arrow", "PaletteMetalCharge", "AvatarM1", "EnemyStrikeZone10"),
})

local coreFallback = table.freeze({
	RiserShort = "PaletteElecCharge",
	RiserLong = "PalettePortalCharge",
	Crack = "AvatarF",
	Thump = "Land",
	Tail = "PaletteEarthImpactTail",
	Sting = "AvatarR",
})

function Palettes.Profile(speciesId)
	return speciesById[speciesId]
end

-- Returns nil for a data-only or unknown species. Use the observed kit clocks
-- for release and contact; the authored total limits the end of the tail.
function Palettes.Timing(speciesId, slot)
	local profile = speciesById[speciesId]
	if not profile or not profile.total or not profile.total[slot] then
		return nil
	end
	local speed = 1
	if slot == "M1" then
		speed = if profile.tempo == "Rapid" then 1.1 elseif profile.tempo == "Heavy" then 0.9 else 1
	end
	return profile.total[slot], speed
end

function Palettes.ChargeOffset(length, secondsToRelease, speed)
	return math.clamp(length - math.max(secondsToRelease, 0) * speed, 0, length)
end

local function phased(themeId, layer)
	local entry = themes[themeId]
	return "Palette" .. entry.name .. layer, entry[layer]
end

local function themedPhase(speciesId, slot, phase, primary, secondary)
	if phase == "Riser" then
		if secondary == "SPEED" then return nil end
		return phased(secondary, "Charge")
	end
	if phase == "Crack" then
		if primary == "ELEC" and (slot == "E" or slot == "Q") then
			return "PaletteElecHeavyRelease", "EnemyStrikeZone7"
		elseif speciesId == "S28" then
			return "PaletteWaterInkRelease", "EnemyStrikeZone6"
		end
		return phased(primary, "Release")
	end
	local id = if phase == "Tail" then secondary else primary
	if id == "PLANT" and speciesId == "S46" and (slot == "E" or slot == "F" or slot == "Q") then
		return "PalettePlantHeal", "PetHealed"
	elseif slot == "Q" and (id == "BEAST" or id == "GOLD" or id == "BELL" or id == "ELEC") then
		local fallback = if id == "BELL" then "AscensionGate" elseif id == "ELEC" then "EnemyStrikeZone7" else themes[id].ImpactTail
		return "Palette" .. themes[id].name .. "UltimateImpact", fallback
	elseif phase == "Tail" and id == "FIRE" then
		return "PaletteFireBurnTail", "PaletteFireImpactTail"
	elseif phase == "Tail" and id == "TIME" then
		return "PaletteTimeHoldTail", "RespawnPlateTick"
	end
	return phased(id, "ImpactTail")
end

-- Accent cuts are one-shots, never part of a sustained middle loop.
local accents = {
	ELEC = "Crack", WIND = "Crack", ROCKET = "Crack", SPEED = "Crack",
	FIRE = "Tail", ICE = "Tail", EARTH = "Tail", WATER = "Tail",
	PSI = "Tail", METAL = "Tail", BLADE = "Tail", SAND = "Tail",
	COSMIC = "Tail", GOLD = "Tail", BELL = "Tail", SHADOW = "Tail",
	BEAST = "Riser", PLANT = "Thump", GAG = "Thump",
}

-- Returns the core, themed and any move-specific accent in playback order.
-- owner is true for the local player's manual cast or their own autonomous pet.
-- An optional bindings table permits isolated testing of incomplete asset maps.
function Palettes.Resolve(speciesId, slot, phase, owner, bindings)
	local result = {}
	local profile = speciesById[speciesId]
	if not profile or not profile.total or not profile.total[slot] then return result end
	local assets = bindings or bank
	local seen = {}
	local function add(preferred, fallback)
		local cue = if preferred and assets[preferred] then preferred else fallback
		local asset = cue and assets[cue]
		if not asset then return end
		-- Each emitted layer is distinct even when two cues reuse the same recording.
		local first = if type(asset) == "table" then asset[1] else asset
		if first and not seen[first] then
			seen[first] = true
			table.insert(result, cue)
		end
	end
	if phase == "Sting" then
		if slot == "Q" and owner then
			add("PaletteCoreSting", coreFallback.Sting)
		end
		return result
	end
	if phase ~= "Riser" and phase ~= "Crack" and phase ~= "Thump" and phase ~= "Tail" then return result end
	if phase == "Riser" and slot == "M1" then return result end
	local core = if phase == "Riser" then (if slot == "Q" then "RiserLong" else "RiserShort") else phase
	if phase ~= "Tail" or slot == "E" or slot == "Q" then
		add("PaletteCore" .. core, coreFallback[core])
	end
	local primary = if speciesId == "S44" and slot == "Q" then "ROCKET" else profile.primary
	if speciesId == "S34" and slot == "R" then
		primary = "GAG"
	end
	local secondary = profile.secondary or primary
	add(themedPhase(speciesId, slot, phase, primary, secondary))
	if slot == "E" or slot == "Q" or (primary == "GAG" and phase == "Thump") then
		local accent = if accents[primary] == phase then primary else secondary
		if accents[accent] == phase then
			add("Palette" .. themes[accent].name .. "Extra")
		end
	end
	return result
end

-- Call once when installing the director hook. Keep pre-existing gameplay cues'
-- mix profiles intact. Cast callers pass {cast = true, origin = ...} to Sound.Play.
function Palettes.Register(sound)
	for cue in bank do
		if string.sub(cue, 1, 7) == "Palette" and not sound.Cues()[cue] then
			sound.Register(cue, { bus = "CastSFX", volume = 0.42, minGap = 0.028, library = true })
		end
	end
end

-- Cast voices have individual lifetimes so a canceled cast cannot stop a pooled
-- sound that has since been borrowed by another player. Durations are in seconds.
function Palettes.StartVoice(sound, cue, options)
	local duration = options.duration
	if duration <= 0 or not bank[cue] then return nil end
	local start = os.clock()
	local voice = sound.StartLoop(cue, {
		cast = true, origin = options.origin, parent = options.parent,
		volume = options.volume, pitch = options.pitch,
		rollOffMin = options.rollOffMin or 14, rollOffMax = options.rollOffMax or 160,
	})
	if not voice then return nil end
	local channel = voice.sound
	-- Reused recordings may normally randomize pitch on their gameplay bus.
	voice.SetSpeed(options.pitch or 1)
	if string.sub(cue, -5) == "Extra" then
		options.sustain = false
	end
	channel.Looped = options.sustain == true
	channel.Ended:Once(function()
		voice.Stop()
	end)
	if options.alignEnd then
		channel:Pause()
	end
	local function align()
		if voice.stopped then return end
		local length, speed = channel.TimeLength, channel.PlaybackSpeed
		local remaining = duration - (os.clock() - start)
		if remaining <= 0 then
			voice.Stop()
		elseif options.alignEnd then
			local delay = math.max(0, remaining - length / speed)
			task.delay(delay, function()
				if voice.stopped then return end
				local left = duration - (os.clock() - start)
				if left <= 0 then return end
				channel.TimePosition = Palettes.ChargeOffset(length, left, speed)
				channel:Resume()
			end)
		elseif options.sustain and length > 0 then
			-- Sustain the body only when the recording is shorter than the move.
			channel.Looped = length / speed < remaining
			if channel.Looped then
				channel.LoopRegion = NumberRange.new(length * 0.25, length * 0.75)
				channel.PlaybackRegionsEnabled = true
			end
		elseif options.offset then
			channel.TimePosition = math.min(length, options.offset * speed)
		end
	end
	if channel.IsLoaded then
		align()
	else
		channel.Loaded:Once(align)
	end
	local fade = math.min(options.fade or 0, duration)
	task.delay(duration - fade, function()
		voice.Stop(fade)
	end)
	return voice
end

-- Legacy roster and ground starters receive the same server events, without
-- the overhaul director. Keep each sound owned by its accepted cast.
function Palettes.Phase(sound, state, phase, position)
	local p = state.accept
	local id = state.pet.Id
	local slot = ({ "M1", "E", "F", "R", "Q" })[p.slot]
	local total, speed = Palettes.Timing(id, slot)
	if not total then return end
	local owner = p.ownerId == game:GetService("Players").LocalPlayer.UserId
	local camera = workspace.CurrentCamera
	if not owner and (not camera or (camera.CFrame.Position - position).Magnitude > 90) then return end
	local finish = if phase == "Riser" then p.releaseAt else p.acceptedAt + total
	-- Single-beat moves can send Thump and Tail on the very same frame.
	-- When both select the same recording, use one voice with the tail envelope.
	local tail = if phase == "Thump" then Palettes.Resolve(id, slot, "Tail", owner) else nil
	local now = workspace:GetServerTimeNow()
	if tail then
		state.impactAudio = {}
		state.impactTime = now
	end
	for layer, cue in Palettes.Resolve(id, slot, phase, owner) do
		if phase == "Tail" and state.impactAudio and state.impactAudio[cue] and now - state.impactTime < 0.08 then
			continue
		end
		local shared = tail and table.find(tail, cue)
		local tailLayer = shared or (phase == "Tail" and layer)
		local voice = Palettes.StartVoice(sound, cue, {
			origin = if phase == "Sting" then nil else position,
			pitch = speed, volume = (if owner then 0.69 else 0.48) * (if layer == 1 then 0.8 else 1),
			duration = finish - now,
			alignEnd = phase == "Riser", sustain = tailLayer and tailLayer > 1,
			fade = if tailLayer then 0.12 else 0,
			rollOffMax = 90,
		})
		if voice then
			if shared then
				state.impactAudio[cue] = true
			end
			if phase == "Riser" then
				table.insert(state.chargeVoices, voice)
			end
			table.insert(state.castVoices, voice)
		end
	end
end

function Palettes.Stop(voices)
	for _, voice in voices do
		voice.Stop()
	end
	table.clear(voices)
end

return table.freeze(Palettes)
