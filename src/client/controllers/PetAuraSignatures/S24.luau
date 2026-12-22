--!nonstrict
-- S24 Starglide: signature module for its tier I aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/S24.md (rows arrive from PetAuraCatalog).
--
-- The rig has no board mesh: the puffin hovers with its feet on an unseen board, so "the board" is the plane under
-- its feet (the rig pivot, which floats above the floor). The generic builders make every row; this module places
-- the ones that name the board and runs the wave:
--   row 1   the GP.Wave print keeps one bearing in the pet's frame, so the starry crest always runs forward
--   row 2   the Under mist rises from the board, under the body
--   row 4   the star motes stream back through the body box (emitted toward the tail, locked to the pet)
--   row 5   the barrel wave: MK.WaveCurl stands behind the board, its wall across the pet and its lip curling
--           forward over the tail, in deep with a second crest shell. CU.StarCurl packets of star dust rise its face
--           and curl over the lip at the row's 8/s. MV.Grow: 0.5H wide at rest, growing to 1.0H at full speed
--   row 6   the light sits on the board
-- Everything is fixed in the pet's frame, so the wave moves rigidly with the puffin: nothing trails.
local Kit = require(script.Parent.AuraKit)

local Sig = {}

local FULL_SPEED = 24 -- studs/s at which the wave reaches 1.0H
local CURL_LIFE = 1.6 -- seconds: one CU.StarCurl packet (its bake's life)

function Sig.prepare(ctx)
	local d = ctx.data
	local H = ctx.H
	local lo, hi = Kit.bounds(ctx)
	local cx = (lo.X + hi.X) * 0.5
	local cz = (lo.Z + hi.Z) * 0.5
	d.board = Kit.pivotAttachment(ctx, "AuraBoard", Vector3.new(cx, 0.02 * H, cz))
	ctx.sites[2] = { d.board }
	ctx.sites[6] = { d.board }
	-- Row 5: the wave's foot sits on the board behind the tail; its lip (native anchor at -Z) leans forward.
	d.waveAt = Vector3.new(cx, 0, hi.Z + 0.05 * H)
	d.wave = Kit.pivotAttachment(ctx, "AuraWave", d.waveAt)
	ctx.sites[5] = { d.wave }
	d.dust = Kit.pivotAttachment(ctx, "AuraWaveDust", d.waveAt + Vector3.new(0, 0.225 * H, 0))
end

function Sig.build(ctx)
	local d = ctx.data
	local H = ctx.H
	-- Row 1: one bearing for the crest.
	for _, item in ctx.items(1) do
		item.instance.Rotation = NumberRange.new(0)
		item.instance.RotSpeed = NumberRange.new(0)
	end
	-- Row 4: motes stream back from the body box (Back is +Z of the box, the tail side).
	for _, item in ctx.items(4) do
		local e = item.instance
		e.EmissionDirection = Enum.NormalId.Back
		e.Speed = NumberRange.new(0.25 * H, 0.45 * H)
		e.SpreadAngle = Vector2.new(14, 14)
		e.Drag = 0.6
	end
	-- Row 5: the wave mesh is placed each frame; the dust packets ride the wave's attachment.
	d.curls = ctx.items(5)
	for _, item in d.curls do
		Kit.absolute(ctx, item)
	end
	local row = ctx.layers[5]
	local e, opacity = ctx.emitter(5, "CU.StarCurl", d.dust)
	e.Name = "Aura05_StarCurl"
	e.Color = ColorSequence.new(Color3.new(1, 1, 1)) -- baked in the sheet's deep and second
	e.Lifetime = NumberRange.new(CURL_LIFE)
	e.Speed = NumberRange.new(0)
	e.SpreadAngle = Vector2.new(0, 0)
	e.Rotation = NumberRange.new(0)
	e.RotSpeed = NumberRange.new(0)
	e.Acceleration = Vector3.zero
	e.LightEmission = 0.6
	e.LockedToPart = true
	d.curlEmitter = e
	d.curlItem = ctx.register(5, "emitter", e, { rate = row.rate or 8, opacity = opacity, mover = "MV.Lock" })
	d.grow, d.last = 0, nil
end

function Sig.step(ctx, f, dt, now)
	local d = ctx.data
	if not d.curls then
		return
	end
	local H = ctx.H
	local pivot = ctx.model:GetPivot()
	-- Speed from the pivot's travel this frame, eased.
	local speed = 0
	if d.last and dt > 0 then
		speed = ((pivot.Position - d.last) * Vector3.new(1, 0, 1)).Magnitude / dt
	end
	d.last = pivot.Position
	local want = math.clamp(speed / FULL_SPEED, 0, 1)
	d.grow += (want - d.grow) * math.min(1, dt * (if want > d.grow then 2.5 else 1.2))
	local k = 1 + d.grow -- 0.5H at rest, 1.0H at full speed
	local entry = ctx.mesh("MK.WaveCurl")
	local width = 0.5 * H * k
	for _, item in d.curls do
		if item.instance then
			if not item.styled then
				item.styled = true
				item.instance.Material = Enum.Material.Glass
				item.opacity = 0.65
				if entry and entry.outlineMeshId then
					local part = item.instance
					ctx.withMesh("WaveCurlOutline", entry.outlineMeshId, function(o)
						if not part.Parent then
							o:Destroy()
							return
						end
						o.Name = "Aura05_WaveCrest"
						o.Color = ctx.palette.second
						o.Material = Enum.Material.Neon
						o.Anchored = true
						o.CanCollide, o.CanQuery, o.CanTouch, o.CastShadow = false, false, false, false
						o.Parent = ctx.folder
						item.crest = o
					end)
				end
			end
			-- The mesh's pivot (its foot) goes on the board behind the tail; MeshPart CFrame is the box centre.
			local base = pivot * CFrame.new(d.waveAt)
			local centre = base * CFrame.new(-(entry and entry.pivot or Vector3.zero) * width)
			item.state.place = centre
			item.state.k = k
			if item.crest and entry then
				item.crest.Size = entry.outlineNativeSize * width
				item.crest.CFrame = centre * CFrame.new(entry.outlineOffset * width)
				item.crest.Transparency = 1 - (1 - item.instance.Transparency) * 0.45
			end
		end
	end
	-- The dust packets grow with the wave and sit on its face.
	if d.curlEmitter then
		local size = math.min(9, width * 1.15)
		if math.abs((d.curlSize or 0) - size) > 0.05 then
			d.curlSize = size
			d.curlEmitter.Size = NumberSequence.new(size)
		end
		-- The packets centre on the wave's face, half its height up.
		d.dust.WorldCFrame = pivot * CFrame.new(d.waveAt + Vector3.new(0, 0.45 * width, 0.05 * width))
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
