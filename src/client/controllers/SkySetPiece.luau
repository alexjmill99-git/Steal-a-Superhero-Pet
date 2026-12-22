--!nonstrict
-- SkySetPiece: one client-side arbiter for ability set pieces that restyle this client's sky (batch 4, 2 Dec).
--
-- Why: each sky cast used to save Lighting/Atmosphere at its own start and put them back at its own end, so a second
-- cast that began mid-way through the first saved the first's sky as its "base" and left it stuck after both ended
-- (S47 Q then L01 Q one second apart: ClockTime 17.98 instead of 13.67, Brightness 0.545 instead of 2.35).
--
-- Contract
--   local piece = SkySetPiece.Push(owner, props?)  -- owner: a short label ("S47"); props: optional first targets
--   piece:Set(props)                               -- update this piece's target values (call every frame or on change)
--   piece:Base(group, key) -> value | nil          -- the true base of a key (what the sky was before any live piece
--                                                     touched it); compute targets from this, never from the live value
--   piece:Pop()                                    -- this piece is over (idempotent)
--   props = { Lighting = { ClockTime = 18, Brightness = 0.5, Ambient = c, ... },
--             Atmosphere = { Color = c, Decay = c, Haze = 1.6, Glare = 0.6, Density = 0.34, ... },
--             Sky = { StarCount = 5000, CelestialBodiesShown = false, ... },
--             ColorCorrection = { Brightness = -0.1, Contrast = 0.1, Saturation = 0, TintColor = c } }
--
-- Rules
--   * A key's base is read from the live value the first time any live piece touches it (Set or Base) and written
--     back when the last live piece that touched it pops; then the key is forgotten, so the next piece re-reads it.
--   * While pieces overlap, each key shows the target of the most recently pushed live piece that has a target for
--     it (push order, not Set order); a key no live piece has a target for shows its base.
--   * Atmosphere and Sky apply to the Lighting's existing Atmosphere / Sky (first child of that class) and are skipped
--     when there is none (Base returns nil): the arbiter never adds one, so a map without them looks the same.
--   * ColorCorrection is one ColorCorrectionEffect owned by the arbiter ("SkySetPieceGrade" under Lighting, neutral
--     at creation), created the first time a piece touches it and destroyed when its last key is restored.
--   * Lighting.ExposureCompensation is never touched: the Cast Director owns it (exposureState). Setting it here is
--     ignored with one warning. The Director's own grades and its Atmosphere sky tint are separate; the Director
--     adopts what it finds in Atmosphere.Color/Decay as its base, which these restores keep clean; a Color/Decay base
--     captured while the Director's tint is live comes from CastDirector.SkyBase() (the untinted colours).
--   * Anything else that writes the same keys while a piece is live is overwritten by the next Set and by the restore.
local Lighting = game:GetService("Lighting")

local SkySetPiece = {}

local GROUPS = { Lighting = true, Atmosphere = true, Sky = true, ColorCorrection = true }
local FORBIDDEN = { ["Lighting.ExposureCompensation"] = true }
local warned = {}

local stack = {} -- live pieces, in push order (last = most recent)
local records = {} -- [id "Group.Key"] = { group, key, inst, base, users }
local grade = nil -- the arbiter's ColorCorrectionEffect
local gradeKeys = 0
local serial = 0

local function newGrade()
	local g = Instance.new("ColorCorrectionEffect")
	g.Name = "SkySetPieceGrade"
	g.Enabled = true
	g.Brightness, g.Contrast, g.Saturation, g.TintColor = 0, 0, 0, Color3.new(1, 1, 1)
	g.Parent = Lighting
	return g
end

local function instanceFor(group)
	if group == "Lighting" then
		return Lighting
	elseif group == "Atmosphere" then
		return Lighting:FindFirstChildOfClass("Atmosphere")
	elseif group == "Sky" then
		return Lighting:FindFirstChildOfClass("Sky")
	elseif group == "ColorCorrection" then
		if not (grade and grade.Parent) then
			grade = newGrade()
		end
		return grade
	end
	return nil
end

local function write(rec, value)
	local inst = rec.inst
	if inst ~= Lighting and inst.Parent == nil then
		return
	end
	if inst[rec.key] ~= value then
		inst[rec.key] = value
	end
end

local function resolve(id)
	for i = #stack, 1, -1 do
		local v = stack[i].targets[id]
		if v ~= nil then
			return v
		end
	end
	return records[id].base
end

-- Registers `piece` as touching group.key (capturing the base on first touch by any live piece); nil when the group
-- has no instance (no Atmosphere / Sky) or the key is the Director's.
local function touch(piece, group, key)
	if piece.popped or not GROUPS[group] then
		return nil
	end
	local id = group .. "." .. key
	if FORBIDDEN[id] then
		if not warned[id] then
			warned[id] = true
			warn(("SkySetPiece: %s is the Cast Director's; %s's write ignored"):format(id, tostring(piece.owner)))
		end
		return nil
	end
	local rec = records[id]
	if not rec then
		local inst = instanceFor(group)
		if not inst then
			return nil
		end
		local base = inst[key]
		if id == "Atmosphere.Color" or id == "Atmosphere.Decay" then
			-- batch 7 merged check (11 Dec): a piece that first touches these while the Cast Director's sky tint is live
			-- would capture the tinted colour as its base and restore the tint for good; take the Director's untinted base
			local okDir, director = pcall(require, script.Parent:WaitForChild("CastDirector", 1))
			if okDir and type(director) == "table" and type(director.SkyBase) == "function" then
				local color, decay = director.SkyBase()
				if color and decay then
					base = if key == "Color" then color else decay
				end
			end
		end
		rec = { group = group, key = key, inst = inst, base = base, users = 0 }
		records[id] = rec
		if group == "ColorCorrection" then
			gradeKeys += 1
		end
	end
	if not piece.touched[id] then
		piece.touched[id] = true
		rec.users += 1
	end
	return rec, id
end

local Piece = {}
Piece.__index = Piece

function Piece:Base(group, key)
	local rec = touch(self, group, key)
	return if rec then rec.base else nil
end

function Piece:Set(props)
	if self.popped or type(props) ~= "table" then
		return
	end
	for group, values in props do
		if type(values) == "table" then
			for key, value in values do
				local rec, id = touch(self, group, key)
				if rec then
					self.targets[id] = value
					write(rec, resolve(id))
				end
			end
		end
	end
end

function Piece:Pop()
	if self.popped then
		return
	end
	self.popped = true
	local at = table.find(stack, self)
	if at then
		table.remove(stack, at)
	end
	for id in self.touched do
		local rec = records[id]
		if rec then
			rec.users -= 1
			if rec.users <= 0 then
				write(rec, rec.base)
				records[id] = nil
				if rec.group == "ColorCorrection" then
					gradeKeys -= 1
				end
			else
				write(rec, resolve(id))
			end
		end
	end
	self.touched, self.targets = {}, {}
	if gradeKeys <= 0 and grade then
		grade:Destroy()
		grade, gradeKeys = nil, 0
	end
end

function SkySetPiece.Push(owner, props)
	serial += 1
	local piece = setmetatable({ owner = owner, serial = serial, touched = {}, targets = {}, popped = false }, Piece)
	table.insert(stack, piece)
	if props then
		piece:Set(props)
	end
	return piece
end

-- Studio/test readout: live pieces (oldest first) and the keys held with their bases.
function SkySetPiece.Live()
	local owners, keys = {}, {}
	for _, piece in stack do
		table.insert(owners, ("%s#%d"):format(tostring(piece.owner), piece.serial))
	end
	for id, rec in records do
		keys[id] = { base = rec.base, users = rec.users }
	end
	return { pieces = #stack, owners = owners, keys = keys, grade = grade ~= nil }
end

return SkySetPiece
