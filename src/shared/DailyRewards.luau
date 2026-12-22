-- Fresh 03:44.5 shows all seven calendar slots and a 23:59:58 timer after the first claim.
-- Project wrapper equivalents come from the World One balance catalog.
local DailyRewards = {}
local Evolution = require(script.Parent.Pets.Evolution)
DailyRewards.Shards = if require(script.Parent.Pets.PackCatalog).Rules.sources then Evolution.Grants.daily else 0
DailyRewards.GroupId = 4515569 -- Styx Studios
DailyRewards.GroupPack = "Horizon"
DailyRewards.NotifyPack = "Horizon" -- Free Rewards: enable notifications
DailyRewards.PackNames = { Horizon = "Horizon Hero Pack" }

local DAY_SECONDS = 86400
DailyRewards.Days = {
	{ pack = "Relay", quantity = 1, label = "Relay Hero Pack" },
	{ pack = "Mystery", quantity = 1, label = "Mystery Hero Pack" },
	{ pack = "Field", quantity = 2, label = "2 Field Hero Packs" },
	{ pack = "Sunfoil Guild", quantity = 1, label = "Sunfoil Guild" },
	{ pack = "Horizon", quantity = 1, label = "Horizon Hero Pack" },
	{ pack = "Meridian", quantity = 1, label = "Meridian Hero Pack" },
	{ pack = "Polar Soundings", quantity = 1, label = "Polar Soundings" },
}

function DailyRewards.Status(state, now)
	-- Proposal: an absence preserves the next reward. After the seventh, start the cycle again.
	local day = (state.dailyClaims or 0) % #DailyRewards.Days + 1
	-- A legacy profile only recorded a UTC day. Honour its existing unlock once.
	local nextClaimAt = state.dailyNextClaimAt or (if state.dailyDay then (state.dailyDay + 1) * DAY_SECONDS else 0)
	return day, nextClaimAt, now >= nextClaimAt
end

function DailyRewards.Advance(state, now)
	local day, _, ready = DailyRewards.Status(state, now)
	if not ready then
		return nil
	end
	state.dailyClaims = (state.dailyClaims or 0) + 1
	state.dailyNextClaimAt = math.floor(now) + DAY_SECONDS
	state.dailyDay = math.floor(now / DAY_SECONDS)
	return DailyRewards.Days[day], day, DailyRewards.Shards
end

return DailyRewards
