--!nonstrict

-- Generic pooled instance factory with a hard cap (build/phases/15a §6).
--
--   local pool = Pools.new({ cap = 24, create = fn() -> T, reset = fn(T)?, evict = fn(T, pool)? })
--   local item = pool:Acquire()   -- reuses a free item, creates one below the cap, or evicts
--   pool:Release(item)            -- returns a live item to the free list (calls reset)
--
-- At the cap, Acquire calls evict(oldest, pool) first. If evict released something (for example
-- it snapped a flight to its target and called pool:Release), the freed item is reused. Otherwise
-- the oldest live item is force-recycled (reset) and handed back as the new item.

local Pools = {}

export type Options<T> = {
	cap: number,
	create: () -> T,
	reset: ((T) -> ())?,
	evict: ((T, any) -> ())?,
}

local Pool = {}
Pool.__index = Pool

function Pools.new<T>(options: Options<T>)
	assert(type(options.create) == "function", "Pools.new needs create")
	local self = setmetatable({
		cap = math.max(1, options.cap or 16),
		create = options.create,
		reset = options.reset,
		evict = options.evict,
		free = {},
		live = {}, -- oldest first
		evictions = 0,
	}, Pool)
	return self
end

function Pool:Acquire()
	local item = table.remove(self.free)
	if item == nil and #self.live < self.cap then
		item = self.create()
	end
	if item == nil then
		local oldest = self.live[1]
		self.evictions += 1
		if self.evict then
			self.evict(oldest, self)
		end
		item = table.remove(self.free)
		if item == nil then
			-- Evict did not release anything: recycle the oldest in place.
			local index = table.find(self.live, oldest)
			if index then
				table.remove(self.live, index)
			end
			if self.reset then
				self.reset(oldest)
			end
			item = oldest
		end
	end
	table.insert(self.live, item)
	return item
end

-- Returns false when the item was not live (already released or recycled).
function Pool:Release(item): boolean
	local index = table.find(self.live, item)
	if not index then
		return false
	end
	table.remove(self.live, index)
	if self.reset then
		self.reset(item)
	end
	table.insert(self.free, item)
	return true
end

function Pool:IsLive(item): boolean
	return table.find(self.live, item) ~= nil
end

function Pool:Count(): number
	return #self.live
end

-- Live items, oldest first. Copy: safe to Release while iterating.
function Pool:Live()
	return table.clone(self.live)
end

function Pool:Stats()
	return { live = #self.live, free = #self.free, cap = self.cap, evictions = self.evictions }
end

return Pools
