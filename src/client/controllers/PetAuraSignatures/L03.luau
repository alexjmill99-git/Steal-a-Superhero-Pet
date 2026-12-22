--!nonstrict
-- L03 Stillwind: signature module for its special aura.
-- Sheet: reference-analysis/build/production/special-pet-auras/sheets/L03.md (rows arrive from PetAuraCatalog).
--
-- Placed here:
--   row 2   dust motes spawned on a 1.8R shell all round, stalling at 1.1R (1.0R after 6 s idle), hanging 2 s
--   row 3   refraction static flashing on the 1.1R shell where the motes stall
--   rows 7, 9, 13  the wingtips (each wrist pushed out to the skin's span) and a speck circling each orb
--   row 10  two glows behind the eye band, offsets from the head
--   rows 11, 12  the two AK.OrbUV at the wrists, each carrying its own bake (CU.PullOrb left, CU.PushOrb right);
--           they trail on a spring while moving
-- The beat (9 s): both orbs leave the wrists and circle each other before the chest (0.6 s); they merge into a
-- violet sphere 0.5H across with a core centre and dark rim while the RingOut runs to 1.3R (1.2 s); it splits
-- back into the two orbs and the stalled dust resumes (1 s). Every third beat a DomeSmooth lined with CU.StarDome
-- opens to 1.6R for 1.5 s at 40% for the owner, 15% for others.
local Players = game:GetService("Players")
local Kit = require(script.Parent.AuraKit)

local Sig = {}

Sig.skip = {}

local function bone(ctx, name)
	-- Bones only: a rig can also carry art folders with bone names (BlockArt.Head).
	for _, d in ctx.model:GetDescendants() do
		if d.Name == name and d:IsA("Bone") then
			return d
		end
	end
	return nil
end

function Sig.prepare(ctx)
	local d = ctx.data
	local lo, hi = Kit.bounds(ctx)
	d.lo, d.hi = lo, hi
	local centre = (lo + hi) * 0.5
	d.centre = centre

	-- Rows 2 and 3: two invisible spheres round the body; emitters on a sphere part emit from its surface.
	local function shell(name, radius)
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * radius * 2
		p.Transparency = 1
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Massless = false, false, false, false, true
		p.CFrame = Kit.frame(ctx) * CFrame.new(centre)
		local w = Instance.new("WeldConstraint")
		w.Part0, w.Part1 = p, Kit.skin(ctx)
		w.Parent = p
		ctx.own(p, ctx.folder)
		return p
	end
	d.outer = shell("AuraStallSpawn", 1.8 * ctx.R)
	d.inner = shell("AuraStallShell", 1.1 * ctx.R)
	ctx.sites[2] = { d.outer }
	ctx.sites[3] = { d.inner }

	-- Wrists, wingtips and eyes.
	local wristL, wristR = bone(ctx, "WristL"), bone(ctx, "WristR")
	d.wrists = {}
	d.tips = {}
	for k, w in { wristL, wristR } do
		if w then
			local rest = Kit.rest(ctx, w)
			d.wrists[k] = Kit.boneAttachment(ctx, w, "AuraWrist", Vector3.zero)
			-- The wingtip: out along the wrist's side to 95% of the skin's span.
			local side = if rest.X < centre.X then lo.X else hi.X
			local tip = Vector3.new(centre.X + (side - centre.X) * 0.95, rest.Y, rest.Z)
			d.tips[k] = Kit.boneAttachment(ctx, w, "AuraWingtip", tip - rest)
		end
	end
	if #d.tips > 0 then
		ctx.sites[7] = d.tips
		ctx.sites[13] = d.tips
	end
	local head = ctx.site("head")[1]
	if head then
		local eyes = {}
		for _, s in { -1, 1 } do
			-- Behind the eye band: on the face's front, just inside it.
			table.insert(
				eyes,
				Kit.boneAttachment(ctx, head, "AuraEye", Vector3.new(s * 0.07 * ctx.W, 0.04 * ctx.H, -0.06 * ctx.L))
			)
		end
		ctx.sites[10] = eyes
	end

	-- Orb carriers: attachments on the skin moved to each orb's position every frame; the orbs, their bakes and
	-- the circling specks all follow them.
	d.orbAt = {}
	for k = 1, 2 do
		d.orbAt[k] = ctx.attachment(Kit.skin(ctx), "AuraOrb", Vector3.zero)
	end
	ctx.sites[9] = d.orbAt
	ctx.sites[11] = { d.orbAt[1] }
	ctx.sites[12] = { d.orbAt[2] }
end

function Sig.build(ctx)
	local d = ctx.data
	local R = ctx.R

	-- Row 2: from 1.8R inward to 1.1R; with drag 3 a particle travels speed / 3 before stalling.
	d.dust = ctx.items(2)
	for _, item in d.dust do
		local e = item.instance
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
		e.Speed = NumberRange.new(0.7 * R * 3)
		e.Drag = 3
		e.Lifetime = NumberRange.new(3, 3.2) -- about 1 s in, 2 s hanging at the shell
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.1, 0),
			NumberSequenceKeypoint.new(0.85, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.LockedToPart = true -- owner rule 10 Dec 2026: the stalled dust moves with the bird, never left behind
		item.baseRate = item.rate
	end
	for _, item in ctx.items(3) do
		local e = item.instance
		e.Shape = Enum.ParticleEmitterShape.Sphere
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		e.Speed = NumberRange.new(0)
		e.LockedToPart = true
		item.baseRate = item.rate
	end
	d.static = ctx.items(3)
	for _, item in ctx.items(5) do
		item.opacity = 0.15 -- transparency 0.85
	end

	-- Rows 11 and 12: the orbs. Placed absolutely; each gets its bake on its carrier.
	d.orbs = {}
	for k, rowIndex in { 11, 12 } do
		local item = ctx.items(rowIndex)[1]
		if item then
			Kit.absolute(ctx, item)
			local partId = if k == 1 then "CU.PullOrb" else "CU.PushOrb"
			local e = ctx.emitter(rowIndex, partId, d.orbAt[k])
			e.LockedToPart = true
			e.Speed = NumberRange.new(0)
			e.Rotation = NumberRange.new(0, 360)
			e.Size = NumberSequence.new(0.18 * ctx.H * 2.4)
			e.ZOffset = 0.2
			local card = ctx.register(rowIndex, "emitter", e, { rate = 0.6, opacity = 1 })
			-- Gojo's Blue and Red (owner, 10 Dec 2026): a neon shell in the orb colour, a near-white heart, and a
			-- halo that darkens to the rim colour, so each orb reads as energy, not a ball. Colours from the sheet row.
			local pal = ctx.palette
			local colour = if k == 1 then pal.blue or pal.main else pal.red
			local heart = if k == 1 then pal.ice or pal.core else pal.rose or pal.core
			local rim = if k == 1 then pal.navy or pal.dark else pal.maroon or pal.dark
			e.Color = ColorSequence.new(colour, rim)
			e.LightEmission = 1
			local function glow(size, colours, transparency, rate, life, pull)
				local g = ctx.emitter(rowIndex, "FB.Glow", d.orbAt[k])
				g.LockedToPart = true
				g.Speed = NumberRange.new(0)
				g.Color = colours
				g.LightEmission, g.LightInfluence = 1, 0
				g.Size = NumberSequence.new(size * ctx.H)
				g.Transparency = NumberSequence.new(transparency, 1)
				g.Lifetime = NumberRange.new(life, life * 1.2)
				g.ZOffset = pull
				return ctx.register(rowIndex, "emitter", g, { rate = rate, opacity = 1 - transparency })
			end
			-- The heart is pulled toward the camera so it shows in front of the opaque neon shell.
			local core = glow(0.16, ColorSequence.new(heart), 0.1, 3, 0.5, 0.15 * ctx.H)
			local halo = glow(0.5, ColorSequence.new(colour, rim), 0.55, 2, 0.8, 0.3)
			item.opacity = 1 -- a solid neon shell glows hardest (owner, 10 Dec 2026: neon on both balls)
			local light = Instance.new("PointLight")
			light.Name = "AuraOrbLight"
			light.Color = colour
			light.Range = 0.9 * ctx.R
			light.Shadows = false
			light.Parent = d.orbAt[k]
			ctx.own(light, d.orbAt[k])
			d.orbs[k] = {
				item = item,
				card = card,
				core = core,
				halo = halo,
				light = light,
				colour = colour,
				pos = nil,
				vel = Vector3.zero,
			}
			-- A larger translucent neon sphere around the ball: the neon bloom halo.
			local entry = ctx.mesh("AK.OrbUV")
			if entry then
				local orb = d.orbs[k]
				ctx.withMesh("OrbUV", entry.meshId, function(m)
					m.Name = ("Aura%02d_NeonGlow"):format(rowIndex)
					m.Color = colour
					m.Material = Enum.Material.Neon
					m.Anchored = true
					m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
					m.Transparency = 1
					m.Parent = ctx.folder
					orb.glow = { part = m, base = 0.72, native = entry.nativeSize }
				end)
			end
		end
	end

	-- The merged sphere and the variant dome, made once and kept hidden.
	d.merged = {}
	local function sphere(name, colour, material, transparency)
		local entry = ctx.mesh("AK.OrbUV")
		if not entry then
			return
		end
		ctx.withMesh("OrbUV", entry.meshId, function(m)
			m.Name = name
			m.Color = colour
			m.Material = material
			m.Anchored = true
			m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
			m.Transparency = 1
			m.Parent = ctx.folder
			d.merged[name] = { part = m, base = transparency, native = entry.nativeSize }
		end)
	end
	sphere("AuraMergeRim", ctx.palette.void or ctx.palette.dark, Enum.Material.SmoothPlastic, 0.2)
	sphere("AuraMergeShell", ctx.palette.violet, Enum.Material.Neon, 0.35)
	sphere("AuraMergeCore", ctx.palette.core, Enum.Material.Neon, 0)

	local dome = ctx.mesh("MK.DomeSmooth")
	if dome then
		ctx.withMesh("DomeSmooth", dome.meshId, function(m)
			m.Name = "AuraVariantDome"
			m.Color = ctx.palette.dark
			m.Material = Enum.Material.SmoothPlastic
			m.Anchored = true
			m.CanCollide, m.CanQuery, m.CanTouch, m.CastShadow = false, false, false, false
			m.Transparency = 1
			m.Parent = ctx.folder
			d.dome = { part = m, native = dome.nativeSize }
		end)
	end
	-- The starfield lining: one card emitter on the ground carrier, emitted once per variant.
	local lining = ctx.attachment(ctx.ground, "AuraStarDome", Vector3.zero)
	local se = ctx.emitter(11, "CU.StarDome", lining)
	se.Rate = 0
	se.LockedToPart = true
	se.Speed = NumberRange.new(0)
	se.Rotation = NumberRange.new(0)
	se.RotSpeed = NumberRange.new(0)
	se.Lifetime = NumberRange.new(1.5, 1.5)
	se.Size = NumberSequence.new(math.min(9, 3.2 * ctx.R * 0.5))
	se.Orientation = Enum.ParticleOrientation.FacingCamera
	se.ZOffset = -2
	d.lining, d.liningA = se, lining
	d.beats = 0
end

function Sig.beat(ctx, i, p, f)
	local d = ctx.data
	if i == 0 then
		d.stage, d.p, d.variantAt = nil, nil, d.variantAt
		return
	end
	if i == 1 and d.stage ~= 1 then
		d.beats += 1
		d.converge = {}
		for k, o in d.orbs do
			d.converge[k] = o.pos
		end
	end
	d.stage, d.p = i, p
	if i == 2 and not d.variantAt and d.beats % 3 == 0 and not f.quiet then
		d.variantAt = os.clock()
		local owner = f.owner == nil or f.owner == Players.LocalPlayer
		d.variantOpacity = 0.4 * (if owner then 1 else 0.15 / 0.4)
		d.lining.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 1 - d.variantOpacity),
			NumberSequenceKeypoint.new(0.8, 1 - d.variantOpacity),
			NumberSequenceKeypoint.new(1, 1),
		})
		Kit.emit(ctx, d.lining, 1)
	end
end

local function setSphere(s, cf, diameter, alpha)
	if not s then
		return
	end
	s.part.CFrame = cf
	s.part.Size = s.native * (math.max(diameter, 0.01) / s.native.X)
	s.part.Transparency = if alpha <= 0.01 then 1 else 1 - (1 - s.base) * alpha
end

function Sig.step(ctx, f, _dt, now)
	local d = ctx.data
	if d.stage and not ctx.beating() then
		Sig.beat(ctx, 0, 1, f)
	end
	local t = os.clock()
	local pivot = Kit.frame(ctx)
	local strength = f.strength
	local stage, p = d.stage, d.p or 0
	local R, H = ctx.R, ctx.H

	-- Row 2: the shell tightens to 1.0R after 6 s idle; the dust pauses through the beat and resumes in the decay.
	local stallR = if (f.idleTime or 0) > 6 then 1.0 else 1.1
	for _, item in d.dust do
		item.instance.Speed = NumberRange.new((1.8 - stallR) * R * 3)
		item.rate = if stage == 1 or stage == 2 then 0 else item.baseRate
	end
	d.inner.Size = Vector3.one * stallR * R * 2

	-- Orbs: home at the wrists (springs while moving); in a beat they circle, merge and split before the chest.
	local chest = pivot:PointToWorldSpace(Vector3.new(d.centre.X, d.centre.Y + 0.1 * H, d.lo.Z - 0.15 * ctx.L))
	local mergedAlpha = 0
	for k, o in d.orbs do
		local wrist = d.wrists[k]
		local home = if wrist then wrist.WorldPosition else pivot:PointToWorldSpace(d.centre)
		local target = home
		local a = 1
		if stage == 1 then
			-- Leave the wrists and circle each other before the chest.
			local e = Kit.smooth(p)
			local ang = (k - 1) * math.pi + p * math.pi * 2
			local orbit = pivot:VectorToWorldSpace(Vector3.new(math.cos(ang), math.sin(ang) * 0.4, math.sin(ang) * 0.3))
				* 0.4
				* H
				* (1 - 0.6 * e)
			target = home:Lerp(chest, e) + orbit * e
		elseif stage == 2 then
			target = chest
			a = 1 - Kit.smooth(p * 6)
			mergedAlpha = Kit.smooth(p * 6)
		elseif stage == 3 then
			local e = Kit.smooth(p)
			local side = pivot.RightVector * (if k == 1 then -1 else 1) * 0.3 * H * (1 - e)
			target = chest:Lerp(home, e) + side
			mergedAlpha = 1 - Kit.smooth(p * 4)
			a = Kit.smooth(p * 4)
		end
		-- Owner rule 10 Dec 2026: the orbs sit exactly on their wrists while moving; nothing trails.
		o.pos = target
		o.vel = Vector3.zero
		d.orbAt[k].WorldPosition = o.pos
		o.item.state.place = CFrame.new(o.pos)
			* pivot.Rotation
			* CFrame.Angles(0, t * 0.8 * (if k == 1 then 1 else -1), 0)
		o.item.state.k = 1
		o.item.state.a = a
		o.card.rate = 0.6 * a
		o.core.rate = 3 * a
		o.halo.rate = 2 * a
		o.light.Brightness = 2 * a * f.strength
		setSphere(o.glow, CFrame.new(o.pos), 0.18 * H * 1.5 * (1 + 0.05 * math.sin(t * 6)), a * f.strength)
		local shell = o.item.instance
		if shell and shell:IsA("BasePart") and shell.Material ~= Enum.Material.Neon then
			shell.Material = Enum.Material.Neon
			shell.Color = o.colour
		end
	end

	-- The merged sphere: violet shell 0.5H, core centre, dark rim.
	local cf = CFrame.new(chest)
	local pulse = 1 + 0.04 * math.sin(t * 9)
	setSphere(d.merged.AuraMergeRim, cf, 0.5 * H * 1.06 * pulse, mergedAlpha * strength)
	setSphere(d.merged.AuraMergeShell, cf, 0.5 * H * pulse, mergedAlpha * strength)
	setSphere(d.merged.AuraMergeCore, cf, 0.2 * H * pulse, mergedAlpha * strength)

	-- The rare variant: the dome opens to 1.6R for 1.5 s.
	if d.dome then
		local alpha = 0
		local radius = 0.01
		if d.variantAt then
			local q = (t - d.variantAt) / 1.5
			if q >= 1 then
				d.variantAt = nil
			else
				local open = Kit.smooth(q / 0.25)
				local close = 1 - Kit.smooth((q - 0.8) / 0.2)
				radius = 1.6 * R * open
				alpha = d.variantOpacity * math.min(open, close) * strength
			end
		end
		local g = ctx.ground.CFrame
		local size = d.dome.native * (radius * 2 / d.dome.native.X)
		d.dome.part.Size = size
		d.dome.part.CFrame = g * CFrame.new(0, size.Y * 0.5, 0)
		d.dome.part.Transparency = if alpha <= 0.01 then 1 else 1 - alpha
		d.liningA.Position = Vector3.new(0, radius * 0.6, 0)
	end
end

function Sig.destroy(ctx)
	table.clear(ctx.data)
end

return Sig
