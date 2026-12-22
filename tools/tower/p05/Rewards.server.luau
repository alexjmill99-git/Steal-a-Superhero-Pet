local function verify(value, message)
	if not value then
		error(message or "P05 reward fixture failed", 2)
	end
end
-- Studio Server. Use only the Studio memory profile and the existing runtime bridge.
-- P05-01..04. Fixture kills exercise the real grant, reveal, and transfer functions.
verify(game:GetService("RunService"):IsStudio() and not workspace:GetAttribute("EchowingPersistInStudio"))
local bridge = game.ServerStorage:WaitForChild("EchowingStudioBridge", 30)
local p = game.Players:GetPlayers()[1] or game.Players.PlayerAdded:Wait()
local function call(command, ...)
	return bridge:Invoke("rewards", command, p, ...)
end
local function ledger()
	return call("Ledger")
end
local function untilReady(check)
	local start = os.clock()
	while not check() do
		verify(os.clock() - start < 30, "Studio profile or spawn unavailable")
		task.wait(0.1)
	end
end
untilReady(function()
	return ledger().ready
		and p:GetAttribute("HomeCFrame")
		and p.Character
		and p.Character:FindFirstChild("HumanoidRootPart")
end)
task.wait(2)
untilReady(function()
	return bridge:Invoke("seed", p, { species = "Springback", power = 0, cash = 0, economy = { carry = 0 } })
end)
local previous = p:GetAttribute("TowerFloor")
local policy, pass = p:GetAttribute("PaidLuckEligible"), p:GetAttribute("NativePass_boss")
local function ownership(owned)
	p:SetAttribute("NativePass_boss", owned)
	verify(call("Capacity", 0), "Publish the profile for CommerceManager")
	untilReady(function()
		return (p:GetAttribute("DoubleBossLoot") == true) == owned
	end)
end
local report = {}
local function record(label, l)
	local units = {}
	for _, unit in l.wrappers do
		verify(unit.ownerId == p.UserId and unit.rewardId and unit.grantIndex)
		verify(not unit.tutorialEpic and not units[unit.id])
		units[unit.id] = unit.tier
	end
	local a = l.lastAward
	report[label] = {
		power = l.power,
		cash = l.cash,
		capacity = l.capacity,
		banked = l.packLots,
		banks = l.banks,
		units = units,
		carried = l.carried,
		reserved = l.reserved,
		run = l.runId,
		grant = a and a.rewardId,
		award = a and a.award,
		haul = a and a.haul,
		kept = a and a.wrappers,
		dropped = a and a.excess,
		replaced = a and a.replaced,
		doubled = a and a.doubled,
	}
end
local tiers =
	{ "Apprentice", "Relay", "Field", "Warden", "Horizon", "Meridian", "Zenith", "Nightwatch", "Orbit", "Crown" }
local function win(zone, label, doubled)
	local before = ledger()
	local id = game.HttpService:GenerateGUID(false)
	local grant = { guardian = true, zoneIndex = zone, rewardId = id }
	verify(call("Credit", grant), "credit " .. label)
	local l = ledger()
	local a = l.lastAward
	verify(a.rewardId == id and #a.award == (if doubled then 6 else 3))
	verify(a.doubled == doubled and l.reserved == #a.wrappers)
	verify(l.cash >= before.cash + a.cash and l.power == before.power + a.power, "payout " .. label)
	for i, tier in a.award do
		verify(tier == tiers[if i % 3 == 1 then zone else math.max(1, zone - 1)])
	end
	verify(not call("Bank"), "cannot bank during reveal")
	verify(call("Credit", grant))
	verify(ledger().power == l.power and ledger().cash == l.cash)
	verify(call("Reveal", a.zoneKey) == (#a.wrappers > 0))
	verify(not call("Reveal", a.zoneKey))
	local after = ledger()
	verify(after.reserved == 0 and after.carried == #a.haul)
	verify(#a.wrappers + a.excess == #a.award)
	verify(after.carried == before.carried + #a.wrappers - #a.replaced)
	verify(call("Credit", grant) and ledger().carried == after.carried)
	record(label, after)
	return after
end
local function sameHeld(before, after)
	verify(#before.wrappers == #after.wrappers)
	for i, w in before.wrappers do
		verify(after.wrappers[i].id == w.id and after.wrappers[i].tier == w.tier)
	end
end
local function test()
	-- Keep the hub's walk-in sampler out of the fixture.
	p:SetAttribute("TowerFloor", 2)
	ownership(false)
	p:SetAttribute("PaidLuckEligible", true)
	call("EndRun")
	record("start", ledger())
	for i = 1, #tiers do
		local l = win(i, "tier" .. i, false)
		verify(l.carried == 3 and l.capacity == 5)
		call("EndRun")
	end
	win(1, "yard", false)
	win(2, "grove", false)
	local full = win(2, "full", false)
	verify(full.carried == 5 and p:GetAttribute("BagFull"))
	local after = win(3, "replace", false)
	verify(#after.lastAward.replaced == 3)
	local tally = {}
	for _, w in after.wrappers do
		tally[w.tier] = (tally[w.tier] or 0) + 1
	end
	verify(tally.Field == 1 and tally.Relay == 4)
	for _, w in full.wrappers do
		verify((report.replace.units[w.id] ~= nil) == (w.tier == "Relay"))
	end
	sameHeld(after, win(2, "tie", false))
	sameHeld(after, win(1, "weaker", false))
	local bank = ledger()
	verify(call("Bank"))
	local saved = ledger()
	verify(saved.carried == 0 and saved.packLots == bank.packLots + 5 and saved.banks == bank.banks + 1)
	verify(not call("Bank") and ledger().packLots == saved.packLots)
	record("saved", saved)
	ownership(true)
	local six = win(1, "double", true)
	verify(six.capacity == 6 and six.carried == 6)
	p:SetAttribute("PaidLuckEligible", false)
	local restricted = win(1, "restricted", false)
	verify(restricted.capacity == 5)
	sameHeld(six, restricted)
	p:SetAttribute("PaidLuckEligible", nil)
	sameHeld(six, win(1, "unknown", false))
	p:SetAttribute("PaidLuckEligible", true)
	local upgrade = win(3, "doubleReplace", true)
	verify(#upgrade.lastAward.replaced == 6)
	local improved = win(4, "partial", true)
	verify(#improved.lastAward.replaced == 4 and improved.lastAward.excess == 2)
	verify(call("Capacity", 10))
	verify(win(10, "maxRank", true).capacity == 16)
	verify(win(10, "maxFull", true).carried == 16)
	verify(call("Bank") and ledger().packLots == saved.packLots + 16)
	record("savedTwice", ledger())
end
local ok, err = xpcall(test, debug.traceback)
p:SetAttribute("PaidLuckEligible", policy)
p:SetAttribute("NativePass_boss", pass)
call("Capacity", 0)
p:SetAttribute("TowerFloor", previous)
verify(ok, err)
return report
