-- Private Studio Edit only. Clone the live managers, use in-memory profiles and
-- intercept only the roll stream, presence and storage failures. No live writes.
local runService = game:GetService("RunService")
assert(runService:IsStudio() and not runService:IsRunning() and game.PlaceId == 0, "Private Edit only")
local folder = game.ServerScriptService.Server.managers:Clone()
folder.Name = "P06Transactions"
folder.Parent = game.ServerScriptService
local report = { checks = {}, starters = {}, faults = {} }
local function check(name, condition)
	assert(condition, name)
	table.insert(report.checks, name)
end
local function patch(mod, pattern, replacement)
	local s, count = mod.Source:gsub(pattern, function()
		return replacement
	end, 1)
	assert(count == 1, pattern)
	mod.Source = s
end
local function run()
	local m = folder.PetRoleManager
	patch(m, 'workspace:GetAttribute%("StudioAllPets"%) ~= false', "false")
	patch(
		m,
		"local rollRandom = Random.new%(%)",
		[[
	local rollRandom = Random.new(6)
	local qaRolls, qaLuck = {}, {}
	local original = Catalog
	local Catalog = table.clone(original)
	Catalog.Roll = function(pack, luck, rng)
		table.insert(qaLuck, luck)
		return table.remove(qaRolls, 1) or original.Roll(pack, luck, rng)
	end]]
	)
	patch(
		m,
		"return PetRoleManager%s*$",
		[[
	PetRoleManager.qa = {join=joined, leave=leaving, sessions=sessions, request=handleRequest,
		checkpoint=checkpoint, rolls=qaRolls, luck=qaLuck}
	return PetRoleManager]]
	)
	local roles = require(m)
	local profile = require(folder.PetRoleProfile)
	local pets = game.ReplicatedStorage.Shared.Pets
	local catalog = require(pets.PackCatalog)
	local tutorial = require(game.ReplicatedStorage.Shared.Tutorial)
	local kits = require(pets.AbilityKits)
	local starters = require(pets.Starters)
	local q = roles.qa
	local user, session
	local function request(action, fields)
		local state = session.state
		local cmd = fields or {}
		cmd.action, cmd.session, cmd.revision = action, session.token, state.revision
		cmd.species, cmd.sequence = cmd.species or state.starter or "S01", state.clientHigh + 1
		return q.request(user, cmd), cmd
	end
	local function must(action, fields)
		local result = request(action, fields)
		assert(result.ok, action .. ": " .. tostring(result.message))
		return result
	end
	local function connect(id, species)
		local signal = Instance.new("BindableEvent")
		signal.Parent = folder
		local attrs = {}
		user = {
			UserId = id,
			CharacterAdded = signal.Event,
			SetAttribute = function(_, k, v)
				attrs[k] = v
			end,
			GetAttribute = function(_, k)
				return attrs[k]
			end,
			GetAttributeChangedSignal = function()
				return signal.Event
			end,
		}
		q.join(user)
		session = q.sessions[user]
		assert(session.status == "Ready", session.status)
		if species then
			must("ChooseStarter", { species = species })
		end
	end
	local function reconnect()
		local id = user.UserId
		q.leave(user)
		connect(id)
	end
	local function haul(name, n)
		local lots = {}
		for i = n, 1, -1 do
			table.insert(lots, {
				id = name .. ":" .. user.UserId .. ":" .. i,
				ownerId = user.UserId,
				rewardId = name,
				grantIndex = i,
				tier = "Apprentice",
				zone = "CalibrationYard",
				guardianId = "W1.Custodian",
				revealed = true,
				earned = true,
			})
		end
		return lots
	end
	local function fault(write)
		local real = profile.Commit
		local tries, id = 0, nil
		profile.Commit = function(uid, token, current, draft, op, closing)
			tries += 1
			if tries <= 3 then
				id = id or op
				assert(op == id and draft.openReceipt.id == op, "Draft changed during retry")
				if write then
					local ok, saved = real(uid, token, current, draft, op, closing)
					assert(ok and saved, "Commit failure")
				end
				table.insert(
					report.faults,
					{ written = write, attempt = tries, operation = op, draft = draft.owned[draft.starter].level }
				)
				return false, nil
			end
			profile.Commit = real
			assert(op == id, "Operation changed")
			return real(uid, token, current, draft, op, closing)
		end
	end
	local function open(n)
		return request("OpenPack", { pack = "Apprentice", quantity = n })
	end
	local function ack()
		must("AckOpen", { receiptId = session.state.openReceipt.id })
	end
	for i, id in starters.Order do
		connect(61000 + i, id)
		local n = if i == 1 then 3 else 6
		local name = "tutorial-" .. id
		local bank = haul(name, n)
		session.tutorialStep = tutorial.Index.Bank
		local malformed = haul("cross", 3)
		malformed[2].ownerId += 1
		check(id .. " foreign award rejected", not roles.BankWrappers(user, "foreign", malformed))
		check(id .. " bank", roles.BankWrappers(user, name, bank))
		check(id .. " bank replay", roles.BankWrappers(user, name, bank) and #session.state.packLots == n)
		reconnect()
		local before = must("Snapshot").snapshot
		local lesson = before.tutorialPacks
		check(
			id .. " tagged IDs rejoined",
			lesson
				and lesson.starter == id
				and lesson.ownerId == user.UserId
				and lesson.ids[1] == bank[n].id
				and lesson.ids[2] == bank[n - 1].id
				and lesson.ids[3] == bank[n - 2].id
				and before.guaranteedPack
				and not before.tutorialEpic
				and before.tutorial == tutorial.Index.Open
		)
		check(id .. " one blocked", not open(1).ok and #session.state.packLots == n)
		check(id .. " all blocked", not open(6).ok and #session.state.packLots == n)
		check(id .. " early best blocked", not request("EquipBest").ok)
		check(id .. " manual copy spend retired", not request("Evolve").ok and not request("EvolveAll").ok)
		user:SetAttribute("PaidLuckEligible", true)
		user:SetAttribute("PersonalLuck", 2)
		for _, species in { "S04", "S04", "S05", "S05", "S05", "S05" } do
			table.insert(q.rolls, species)
		end
		table.clear(q.luck)
		if i > 1 then
			fault(i == 3)
		end
		local result, cmd = open(3)
		if i > 1 then
			check(
				id .. " no unconfirmed success",
				not result.ok
					and session.recovery
					and session.state.openReceipt == nil
					and session.state.owned[id].level == 1
					and #session.state.packLots == n
			)
			check(id .. " blocked while saving", not open(3).ok)
			if i == 2 then
				q.checkpoint(session, false)
				result = q.request(user, cmd)
			else
				reconnect()
				check(id .. " expired session", not q.request(user, cmd).ok)
				result = must("Snapshot")
			end
		end
		local view = result.snapshot
		local rec = view.openReceipt
		check(id .. " committed after retry", result.ok and rec and rec.id == cmd.session .. ":ui:" .. cmd.sequence)
		check(id .. " six luck draws only", #q.luck == 6 and q.luck[1] == 2 and q.luck[6] == 2)
		local cards = rec.packDraws
		check(
			id .. " nine ordered cards",
			#cards == 9
				and cards[1].species == id
				and cards[2].species == id
				and cards[3].species == id
				and cards[4].species == "S04"
				and cards[4].new
				and not cards[5].new
				and cards[9].species == "S05"
		)
		local row = rec.evolutions[1]
		local r = kits.Get(id).bySlot[4]
		check(
			id .. " guaranteed R",
			row.species == id
				and row.fromLevel == 1
				and row.toLevel == 3
				and row.steps[1] == 2
				and row.steps[2] == 3
				and #row.moves == 1
				and row.moves[1] == "R"
				and r.level == 3
				and view.level == 3
				and view.count == 1
				and view.keepStarter == id
				and view.primary == id
				and not view.guaranteedEpic
		)
		check(
			id .. " three species",
			#rec.evolutions == 3 and view.roster.S04.level == 2 and view.roster.S05.level == 3
		)
		check(
			id .. " no extra packs spent",
			view.packCount == n - 3 and not view.tutorialPacks and view.tutorial == tutorial.Index.EquipBest
		)
		local remaining = {}
		for _, lot in session.state.packLots do
			assert(lot.grantIndex > 3 and not lot.tutorialEpic, "Wrong extra pack")
			table.insert(remaining, lot.id)
		end
		check(
			id .. " no shard debit",
			view.evolution.balance == before.evolution.balance + require(pets.Evolution).Grants.intro
		)
		check(id .. " free gear", view.trails.owned.T01 and view.auras.owned.A01)
		if i < 3 then
			local again = q.request(user, cmd)
			check(
				id .. " same response replay",
				again.ok
					and again.replayed
					and #again.evolutions == 3
					and #again.packDraws == 9
					and again.snapshot.packCount == n - 3
			)
		end
		reconnect()
		check(
			id .. " resume original receipt",
			session.state.openReceipt.id == rec.id
				and session.state.owned[id].count == 1
				and session.state.owned[id].level == 3
				and session.state.keepStarter == id
				and not open(3).ok
		)
		check(
			id .. " stale acknowledgement",
			not request("AckOpen", { receiptId = "bad" }).ok and session.state.openReceipt.id == rec.id
		)
		ack()
		check(id .. " no stale best", not request("EquipBest", { best = "S05" }).ok and session.state.keepStarter == id)
		local best = must("EquipBest", { best = id }).snapshot
		check(
			id .. " starter kept",
			best.primary == id and not best.keepStarter and not best.openReceipt
				and (if tutorial.Version >= 4 then best.rate == 0 and best.tutorial == tutorial.Index.Pen else best.rate > 0)
		)
		local normal = starters.BestTeam(session.state.owned, id, session.state.places, session.state.vitality, 1, {})
		check(id .. " normal ranking restored", must("EquipBest").snapshot.primary == normal[1])
		reconnect()
		check(
			id .. " no second grant",
			session.state.starterOpening == rec.id
				and not session.state.openReceipt
				and not session.state.keepStarter
				and #session.state.packLots == n - 3
				and session.state.evolution.balance == view.evolution.balance
		)
		table.insert(report.starters, {
			id = id,
			move = r.name,
			lesson = lesson,
			receipt = rec,
			remaining = remaining,
			pen = best.rate,
			nextBest = normal[1],
			shards = view.evolution.balance,
			before = before.roster,
			after = view.roster,
		})
		q.leave(user)
	end
	-- Ten packs, two species passing all four thresholds. Preserve old-rate income
	-- through settlement and keep the wounded companion's fraction of maximum HP.
	connect(61101, "S01")
	local s = session.state
	s.owned.S02 = { count = 1, level = 1 }
	s.discovered.S02 = true
	s.places["1"] = "S02"
	session.vitality.S01 = { hp = 40, maximum = 100, down = false }
	session.tutorialStep = tutorial.Complete
	local oldRate = profile.Rate(s)
	local many = haul("large", 10)
	check("large bank", roles.BankWrappers(user, "large", many) and not session.state.tutorialPacks)
	s = session.state
	local units, settledAt = s.cashUnits, s.settledAt
	for _, spec in { { "S01", 11 }, { "S02", 13 }, { "S03", 6 } } do
		for _ = 1, spec[2] do
			table.insert(q.rolls, spec[1])
		end
	end
	local result, cmd = open(10)
	assert(result.ok, result.message)
	local view = result.snapshot
	local first = result.evolutions[1]
	check(
		"thirty cards four steps",
		#result.packDraws == 30
			and #result.evolutions == 3
			and table.concat(first.steps, ",") == "2,3,4,5"
			and table.concat(first.moves, ",") == "R,Q"
			and view.roster.S01.level == 5
			and view.roster.S01.count == 1
	)
	check(
		"other species surplus",
		view.roster.S02.level == 5
			and view.roster.S02.count == 3
			and view.roster.S03.level == 3
			and view.roster.S03.count == 3
	)
	check("scaled HP", math.abs(session.vitality.S01.hp / first.after.hp - 0.4) < 0.0001)
	check(
		"old rate through settlement",
		session.state.cashUnits == units + (session.state.settledAt - settledAt) * oldRate * 10
	)
	check(
		"new rate after settlement",
		view.rate == catalog.Rate("S02", 5) and view.rate > oldRate and session.state.offlineRate == view.rate
	)
	check("large replay", q.request(user, cmd).replayed and #session.state.evolution.history == 1)
	reconnect()
	check(
		"moves and levels persist",
		session.state.owned.S02.count == 3
			and #session.state.openReceipt.evolutions[1].moves == 2
			and session.state.owned.S01.level == 5
			and session.state.owned.S03.count == 3
	)
	report.large = {
		receipt = view.openReceipt,
		oldRate = oldRate,
		rate = view.rate,
		owned = view.roster,
		vitality = session.state.vitality,
	}
	q.leave(user)
	connect(61102, "S02")
	session.tutorialStep = tutorial.Index.Bank
	local purchase = { kind = "shop", key = "pack/Apprentice/1", luck = 1 }
	for _ = 1, 3 do
		table.insert(q.rolls, "S02")
	end
	check("real shop grant", roles.ApplyPurchase(user, "paid", purchase))
	check("mixed bank", roles.BankWrappers(user, "mixed", haul("mixed", 6)))
	local original = table.concat(session.state.packLots[1].paidDraws, ",")
	for _ = 1, 6 do
		table.insert(q.rolls, "S02")
	end
	local mixed = open(3)
	check(
		"random starter extras",
		mixed.ok
			and mixed.snapshot.level == 4
			and mixed.snapshot.count == 4
			and table.concat(mixed.evolutions[1].steps, ",") == "2,3,4"
	)
	ack()
	reconnect()
	check(
		"paid intact",
		session.state.packLots[1].id == "paid:1" and table.concat(session.state.packLots[1].paidDraws, ",") == original
	)
	local paid = open(1)
	check(
		"paid not consumed",
		paid.ok
			and paid.snapshot.roster.S02.protected == 3
			and paid.snapshot.level == 4
			and paid.snapshot.count == 7
			and paid.snapshot.packCount == 3
			and #paid.evolutions == 0
	)
	ack()
	check("purchase replay", roles.ApplyPurchase(user, "paid", purchase) and #session.state.packLots == 3)
	local extra = open(3)
	check("no second guarantee", extra.ok and not extra.snapshot.openReceipt.tutorial and extra.snapshot.packCount == 0)
	report.mixed = {
		paid = original,
		opening = mixed.snapshot.openReceipt,
		protected = paid.snapshot.roster.S02,
		extras = extra.snapshot.openReceipt,
	}
	q.leave(user)
	connect(61103, "S03")
	session.tutorialStep = tutorial.Index.Bank
	local legacy = haul("legacy", 3)
	legacy[2].tutorialEpic = true
	check("legacy bank", roles.BankWrappers(user, "legacy", legacy) and not session.state.tutorialPacks)
	reconnect()
	local old = open(1)
	check(
		"legacy promise",
		old.ok
			and table.find({ "S13", "S14", "S15", "S16" }, old.packDraws[1].species)
			and old.snapshot.guaranteedEpic == old.packDraws[1].species
			and not old.snapshot.tutorialEpic
	)
	ack()
	reconnect()
	local other = open(2)
	check(
		"legacy once",
		other.ok and #other.packDraws == 6 and other.snapshot.guaranteedEpic == old.snapshot.guaranteedEpic
	)
	report.legacy = { receipt = old.snapshot.openReceipt, epic = old.snapshot.guaranteedEpic }
	q.leave(user)
end
local ok, err = xpcall(run, debug.traceback)
folder:Destroy()
report.ok, report.error = ok, err
return game.HttpService:JSONEncode(report)
