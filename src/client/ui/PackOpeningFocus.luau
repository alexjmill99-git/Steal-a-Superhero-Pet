-- Local visibility for one opening. Keep controllers running so an active
-- trail, newly equipped aura or pooled cast returns in its current state.
local Lighting = game:GetService("Lighting")
local Focus = {}
Focus.__index = Focus

-- LocalTransparencyModifier hides particles already in flight and explicit
-- :Emit() bursts, without clearing them or fighting an emitter's Enabled flag.
local particles = {
	ParticleEmitter = true,
	Beam = true,
	Trail = true,
	Smoke = true,
	Fire = true,
	Sparkles = true,
}
local daylight = { ExpeditionColor = true, GateHighlights = true, CircuitDaylight = true }
local castRoots = {
	AbilityReactionLocal = true,
	AbilityFlipbookFx = true,
	CragfistStress = true,
	EchowingVisuals = true,
	EchowingVFXLive = true,
	EnemyCastFxLive = true,
	EnemyFxPinnedWarnings = true,
	EnemyReactionLocal = true,
	EnemyWarnings = true,
	FeedbackWorld = true,
	RivetclawPlateHeat = true,
	RosterPetCasts = true,
	VfxMeshPool = true,
}

function Focus.new()
	return setmetatable({ masked = {}, bodies = {}, team = {} }, Focus)
end

function Focus:mask(item, key, value)
	if self.masked[item] then
		return
	end
	local state = { key = key, original = item[key], value = value }
	self.masked[item] = state
	item[key] = value
	-- Pet nameplates, camera fades and combat controllers can overwrite a
	-- one-time hide. Follow only the property in use, including pool reuse.
	state.changed = item:GetPropertyChangedSignal(key):Connect(function()
		if self.masked[item] == state and item[key] ~= value then
			state.original = item[key]
			item[key] = value
		end
	end)
end

function Focus:release(item)
	local state = self.masked[item]
	if state then
		self.masked[item] = nil
		state.changed:Disconnect()
		if item[state.key] == state.value then
			item[state.key] = state.original
		end
	end
	local initial = self.bodies[item]
	if initial ~= nil then
		self.bodies[item], self.team[item] = nil, nil
		item.LocalTransparencyModifier = initial
	end
end

function Focus:restore()
	for item in self.masked do
		self:release(item)
	end
	for item in self.bodies do
		self:release(item)
	end
end

-- Avatar and equipped companion geometry still dissolve with the camera.
-- World effects are masked before the first frame, even during mesh warmup.
function Focus:fade(bodyFade, teamFade)
	for item, initial in self.bodies do
		local alpha = if self.team[item] then teamFade else bodyFade
		item.LocalTransparencyModifier = initial + (1 - initial) * alpha
	end
end

function Focus:begin(player, character, world, screen, lens, on)
	local gui = player.PlayerGui
	local function removed(item)
		if self.masked[item] or self.bodies[item] ~= nil then
			self:release(item)
		end
	end
	local function display(item)
		if item ~= screen and (item:IsA("ScreenGui") or item:IsA("BillboardGui")) then
			self:mask(item, "Enabled", false)
		end
	end
	local function post(item)
		if item:IsA("PostEffect") and not lens[item] and not (item.Parent == Lighting and daylight[item.Name]) then
			self:mask(item, "Enabled", false)
		end
	end
	local function observe(item)
		local class = item.ClassName
		if item:IsDescendantOf(world) then
			return
		end
		if particles[class] then
			self:mask(item, "LocalTransparencyModifier", 1)
		elseif class == "BillboardGui" or class == "Highlight" or item:IsA("Light") then
			self:mask(item, "Enabled", false)
		elseif class == "ForceField" then
			self:mask(item, "Visible", false)
		elseif item:IsA("PostEffect") then
			post(item)
		elseif item:IsA("BasePart") or item:IsA("Decal") or class == "SurfaceGui" then
			local root, model = item, nil
			while root.Parent and root.Parent ~= workspace do
				model, root = root, root.Parent
			end
			local name = root.Name
			local companion = name == "EchowingCompanions"
			local species = companion and model and model:GetAttribute("SpeciesId")
			local equipped = species
				and model:GetAttribute("OwnerUserId") == player.UserId
				and (player:GetAttribute("PetTeamSlot" .. species) or 0) > 0
			-- Preserve physical storefront art and the live landscape. Species
			-- casts put their meshes in <species>Fx or ID-prefixed prop folders.
			local effect = castRoots[name]
				or root:IsA("Camera")
				or (companion and item:FindFirstAncestor("PetAura"))
				or (
					root:IsA("Folder")
					and (name:match("Fx$") or name:match("^[SELFP]%d%d%u") or root:GetAttribute("CastId"))
				)
			if class == "SurfaceGui" then
				if effect or root == character or equipped then
					self:mask(item, "Enabled", false)
				end
			elseif effect then
				self:mask(item, "LocalTransparencyModifier", 1)
			elseif root == character or equipped then
				self.bodies[item] = item.LocalTransparencyModifier
				self.team[item] = equipped
			end
		end
	end
	for _, item in gui:GetChildren() do
		display(item)
	end
	on(gui.ChildAdded, display)
	on(gui.ChildRemoved, removed)
	for _, item in Lighting:GetChildren() do
		post(item)
	end
	on(Lighting.ChildAdded, post)
	on(Lighting.ChildRemoved, removed)
	for _, item in workspace:GetDescendants() do
		observe(item)
	end
	on(workspace.DescendantAdded, observe)
	on(workspace.DescendantRemoving, removed)
end

return Focus
