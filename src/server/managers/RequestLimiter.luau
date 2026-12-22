-- These budgets apply to the three player-facing remotes, before any snapshot, quote or cast work.
local RequestLimiter = {}
local budgets = {
	Roles = { burst = 16, rate = 8 },
	Combat = { burst = 24, rate = 12 },
	Commerce = { burst = 6, rate = 2 },
}
local buckets = setmetatable({}, { __mode = "k" })
local lastWarning = {}

function RequestLimiter.Allow(player, remote, now)
	local budget = budgets[remote]
	now = now or os.clock()
	local playerBuckets = buckets[player]
	if not playerBuckets then
		playerBuckets = {}
		buckets[player] = playerBuckets
	end
	local bucket = playerBuckets[remote]
	if not bucket then
		bucket = { tokens = budget.burst, at = now }
		playerBuckets[remote] = bucket
	end
	bucket.tokens = math.min(budget.burst, bucket.tokens + math.max(0, now - bucket.at) * budget.rate)
	bucket.at = now
	if bucket.tokens < 1 then
		-- One line per remote per 30 s across the server. Never log request contents.
		if now >= (lastWarning[remote] or 0) then
			lastWarning[remote] = now + 30
			warn("[Requests] " .. remote .. " exceeded its per-player budget")
		end
		return false
	end
	bucket.tokens -= 1
	return true
end

return RequestLimiter
