-- Run in a private Studio Edit copy. No Init, DataStore, Marketplace prompts or live profiles.
-- For a rollback check, clone the pre-P05 PetRoleProfile as P05Reader before staging the patch.
local rs = game:GetService("RunService")
assert(rs:IsStudio() and not rs:IsRunning() and game.PlaceId == 0, "private Edit only")
local folder = game.ServerScriptService.Server.managers:Clone()
folder.Name = "P05Transactions"
folder.Parent = game.ServerScriptService
local results = { checks = {}, trace = {}, inputs = {} }
local function patch(module, pattern, replacement)
	local source, n = module.Source:gsub(pattern, function()
		return replacement
	end, 1)
	assert(n == 1, pattern)
	module.Source = source
end
local function run()
	local mod = folder.PetRoleManager
	patch(mod, 'workspace:GetAttribute%("StudioAllPets"%) ~= false', "false")
	patch(
		mod,
		"return PetRoleManager%s*$",
		[[
	PetRoleManager.qa = {join=joined, leave=leaving, sessions=sessions, request=handleRequest, checkpoint=checkpoint}
	return PetRoleManager]]
	)
	-- Retain the real receipt index and ProcessReceipt path. Only lookup of the
	-- fake connected user and its readiness check use a simulated connection.
	local commerce = folder.CommerceManager
	patch(commerce, "Players:GetPlayerByUserId%(receipt.PlayerId%)", "Commerce.qaBuyer")
	patch(
		commerce,
		"while player.Parent == Players and os.clock%(%) < deadline do",
		"while player == Commerce.qaBuyer and os.clock() < deadline do"
	)
	patch(
		commerce,
		"return Commerce%s*$",
		[[
	buildIndex()
	Commerce.qaReceipt = processReceipt
	return Commerce]]
	)
	local roles = require(mod)
	local shop = require(commerce)
	local profile = require(folder.PetRoleProfile)
	local old = folder:FindFirstChild("P05Reader") and require(folder.P05Reader)
	local q = roles.qa
	local product = require(game.ReplicatedStorage.Shared.Products).Shop.recovery.id
	local function check(name, condition)
		assert(condition, name)
		table.insert(results.checks, name)
	end
	local function connect(id)
		local signal = Instance.new("BindableEvent")
		signal.Parent = folder
		local attrs = {}
		local player = {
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
		q.join(player)
		local session = q.sessions[player]
		assert(session.status == "Ready", session.status)
		if not session.state.starter then
			local result = q.request(player, {
				action = "OpenStarterPack",
				sequence = 1,
				session = session.token,
				revision = session.state.revision,
				species = "S02",
			})
			assert(result.ok, result.message)
		end
		shop.qaBuyer = player
		return player, session
	end
	local function haul(player, name, count)
		local packs = {}
		for i = 1, count do
			packs[i] = {
				id = name .. ":" .. i,
				ownerId = player.UserId,
				rewardId = name,
				grantIndex = i,
				tier = if i == 1 then "Field" else "Relay",
				zone = "SunwellBasin",
				guardianId = "W1.Regent",
				revealed = true,
				earned = true,
			}
		end
		return packs
	end
	local p, s = connect(51005)
	local function trace(label)
		local st = s.state
		local ids = {}
		for _, lot in st.packLots do
			assert(not table.find(ids, lot.id), "Duplicate " .. lot.id)
			table.insert(ids, lot.id)
		end
		assert(#ids == st.packs.Guardian, label)
		table.insert(results.trace, {
			at = label,
			version = st.version,
			ids = ids,
			banks = table.clone(st.bankOrder),
			losses = #st.losses,
			paid = st.paidReceipts["paid-A"],
			offer = s.packOffer and s.packOffer.id,
			freeLoss = st.freeRecoveryLossId,
			quote = st.pendingGifts[tostring(product)] and st.pendingGifts[tostring(product)].lossId,
		})
	end
	local function reconnect(label)
		local id = p.UserId
		q.leave(p)
		p, s = connect(id)
		trace(label)
	end
	local function choose(id, action)
		table.insert(results.inputs, { loss = id, action = action })
		return q.request(p, { action = action, item = id, session = s.token }).ok
	end
	local function quote(id)
		table.insert(results.inputs, { loss = id, action = "quote" })
		return roles.SetGiftIntent(
			p,
			product,
			{ key = "recovery", lossId = id, token = "token-" .. id, userId = p.UserId }
		)
	end
	local function receipt(id)
		local outcome = shop.qaReceipt({ ProductId = product, PurchaseId = id, PlayerId = p.UserId })
		table.insert(results.inputs, { id = id, action = "ProcessReceipt", result = outcome.Name })
		return outcome == Enum.ProductPurchaseDecision.PurchaseGranted
	end
	local real = profile.Commit
	local function fault(operation, write, times)
		profile.Commit = function(userId, token, current, draft, op, closing)
			if (op == operation or (operation == "gift-intent" and op:match("^gift%-intent:"))) and times > 0 then
				times -= 1
				if write then
					local ok, saved = real(userId, token, current, draft, op, closing)
					assert(ok and saved, operation)
				end
				return false, nil
			end
			return real(userId, token, current, draft, op, closing)
		end
	end
	trace("start")
	check("empty loss", not roles.RecordLoss(p, "loss:empty", {}, true) and not s.packOffer)
	local pending = haul(p, "theft", 1)
	pending[1].pending = true
	check(
		"pending theft excluded",
		not roles.RecordLoss(p, "loss:pending", pending, true) and not s.state.freeRecoveryLossId
	)
	local crossed = haul(p, "other", 1)
	crossed[1].ownerId += 1
	check("wrong owner blocked", not roles.BankWrappers(p, "cross", crossed))
	check("commit carry rank", roles.ApplyPurchase(p, "rank", { kind = "upgrade", key = "carry" }))
	check("capacity at rank one", roles.Ledger(p).capacity == 6)
	p:SetAttribute("DoubleBossLoot", true)
	check("no unknown bonus", roles.Ledger(p).capacity == 6)
	p:SetAttribute("PaidLuckEligible", true)
	check(
		"capacity with bonus",
		roles.Ledger(p).capacity == 7 and q.request(p, { action = "Snapshot" }).snapshot.capacity == 7
	)
	p:SetAttribute("PaidLuckEligible", false)
	check("capacity after restriction", roles.Ledger(p).capacity == 6)
	local bank = haul(p, "bank-A", 3)
	table.insert(bank, bank[1])
	local confirmations = 0
	local function ack(ok, result)
		if ok and result and result.count == 3 then
			confirmations += 1
		end
	end
	fault("bank:bank:A", true, 3)
	local ok, result, waiting = roles.BankWrappers(p, "bank:A", bank, ack)
	check("no optimistic success", not ok and not result and waiting and confirmations == 0 and #s.state.packLots == 0)
	trace("bank acknowledged by store only")
	q.checkpoint(s, false)
	task.wait()
	check("bank reconciled once", confirmations == 1 and #s.state.packLots == 3 and #s.state.bankOrder == 1)
	results.bank = s.state.bankReceipts["bank:A"]
	trace("bank acknowledged by session")
	check("replay same bank", roles.BankWrappers(p, "bank:A", bank))
	check("bank cannot consume a different haul", not roles.BankWrappers(p, "bank:A", haul(p, "extra", 1)))
	check("duplicate cannot cross banks", not roles.BankWrappers(p, "bank:other", bank))
	check("bank excludes loss", not roles.RecordLoss(p, "loss:conflict", bank, true))
	local bankB = haul(p, "bank-B", 3)
	fault("bank:bank:B", false, 3)
	local failed, falseReceipt, retry = roles.BankWrappers(p, "bank:B", bankB, ack)
	check("write failure has no receipt", not failed and not falseReceipt and retry and #s.state.packLots == 3)
	trace("bank B write failed")
	reconnect("leave reconciles B before releasing lease")
	task.wait()
	check(
		"committed rank and banks on rejoin",
		confirmations == 2 and #s.state.packLots == 6 and s.state.capacityRanks == 1 and s.state.paidReceipts.rank
	)
	check(
		"lot metadata",
		s.state.packLots[6].ownerId == p.UserId
			and s.state.packLots[6].grantIndex == 3
			and s.state.packLots[6].rewardId == "bank-B"
	)
	local full = haul(p, "earlier", 5)
	fault("loss:loss:free", true, 3)
	local logged, uncertain = roles.RecordLoss(p, "loss:free", full, true)
	check("no optimistic loss", not logged and uncertain and not s.packOffer)
	q.checkpoint(s, false)
	task.wait()
	check(
		"confirmed free offer",
		s.packOffer and s.packOffer.free and #s.packOffer.tiers == 5 and not quote("loss:free")
	)
	trace("first loss")
	check("wrong loss declined", not choose("wrong", "RecoverPacks"))
	check("accept free", choose("loss:free", "RecoverPacks"))
	check("free replay denied", not choose("loss:free", "RecoverPacks") and #s.state.packLots == 11)
	reconnect("free recovered")
	check("loss replay silent", roles.RecordLoss(p, "loss:free", full, true) and not s.packOffer)
	check("paid offer", roles.RecordLoss(p, "loss:paid", haul(p, "paid", 3), true) and not s.packOffer.free)
	check("paid cannot use free", not choose("loss:paid", "RecoverPacks"))
	fault("gift-intent", true, 3)
	check("unacknowledged quote cannot prompt", not quote("loss:paid"))
	q.checkpoint(s, false)
	check("unprompted reservation released", not roles.GiftIntent(p, product))
	check("quote bound", quote("loss:paid"))
	trace("quoted before disconnect")
	reconnect("quote after reconnect")
	check("cancel token mismatch", not roles.SetGiftIntent(p, product, nil, "other"))
	for i = 1, 9 do
		assert(roles.RecordLoss(p, "loss:" .. i, haul(p, "lost" .. i, 1), true))
	end
	check("original evicted", #s.state.losses == 8 and s.state.losses[1].id == "loss:2")
	check("quote cannot be overwritten", not quote("loss:9"))
	check("quoted identities protected", not roles.BankWrappers(p, "collision", haul(p, "paid", 3)))
	fault("paid:paid-A", true, 3)
	check("late receipt unconfirmed", not receipt("paid-A") and #s.state.packLots == 11)
	q.checkpoint(s, false)
	task.wait()
	trace("late receipt committed")
	check("newer offer retained", s.packOffer and s.packOffer.id == "loss:9")
	check("receipt replay", receipt("paid-A") and #s.state.packLots == 14)
	check(
		"restored originally quoted lots",
		s.state.packLots[12].id == "paid:1" and s.state.packLots[14].id == "paid:3"
	)
	check("unquoted receipt not granted", not receipt("other"))
	check("decline paid", choose("loss:9", "DeclineRecovery") and not quote("loss:9"))
	reconnect("paid recovered")
	check("reconnect paid replay", receipt("paid-A") and #s.state.packLots == 14 and not s.packOffer)
	if old then
		local first = assert(old.Migrate(profile.Copy(s.state)))
		local second = assert(old.Migrate(old.Copy(first)))
		local forward = assert(profile.Migrate(profile.Copy(second)))
		check(
			"rollback reader and forward",
			#forward.packLots == 14
				and forward.paidReceipts["paid-A"].lossId == "loss:paid"
				and forward.capacityRanks == 1
				and forward.bankReceipts["bank:A"].count == 3
				and forward.freeRecoveryLossId == "loss:free"
		)
	end
	q.leave(p)
	p, s = connect(51008)
	local paid = { kind = "shop", key = "pack/Apprentice/1", luck = 1 }
	check("committed paid pack", roles.ApplyPurchase(p, "protected", paid))
	local before = table.concat(s.state.packLots[1].paidDraws, ",")
	check("protect paid pack while banking", roles.BankWrappers(p, "bank:paid", haul(p, "normal", 6)))
	reconnect("purchase and mixed inventory")
	check(
		"paid draws survive",
		#s.state.packLots == 7
			and s.state.packLots[1].id == "protected:1"
			and table.concat(s.state.packLots[1].paidDraws, ",") == before
	)
	check("purchase replay keeps original", roles.ApplyPurchase(p, "protected", paid) and #s.state.packLots == 7)
	q.leave(p)
	for _, case in { "decline", "timeout" } do
		p, s = connect(if case == "decline" then 51006 else 51007)
		local id = "loss:" .. case
		assert(roles.RecordLoss(p, id, haul(p, case, 1), true))
		if case == "decline" then
			check("decline free", choose(id, "DeclineRecovery"))
		else
			s.packOffer.expires = workspace:GetServerTimeNow() - 1
		end
		check(case .. " no late free", not choose(id, "RecoverPacks") and #s.state.packLots == 0)
		reconnect(case .. " rejoined")
		check(
			case .. " next offer paid",
			roles.RecordLoss(p, "next", haul(p, "next", 1), true) and not s.packOffer.free
		)
		q.leave(p)
	end
end
local ok, message = xpcall(run, debug.traceback)
folder:Destroy()
results.ok = ok
results.error = message
return game:GetService("HttpService"):JSONEncode(results)
