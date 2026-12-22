-- Nonnegative decimal integers. Quotes round half up to 1/10000 dollar.
-- Carry four additional places for fractional pen units (rank, rebirth and Index).
-- Never subtract numeric projections. Schema 7 remains readable where it round-trips.
local Ledger = {}
local SAFE = 9007199254740991
local SCALE = 10000

local function digits(n)
	assert(n >= 0 and n < math.huge and n % 1 == 0, "Invalid cash integer")
	return if n == 0 then "0" else string.format("%.0f", n)
end

local function trim(s)
	return (s:gsub("^0+(%d)", "%1"))
end

local function less(a, b)
	return if #a == #b then a < b else #a < #b
end

-- Each column stays small even for a wallet beyond the exact-integer range.
local function combine(a, b, sign)
	if b == "0" then return a end
	local size = math.max(#a, #b)
	local out = table.create(size)
	local carry = 0
	for i = 0, size - 1 do
		local x = if i < #a then a:byte(#a - i) - 48 else 0
		local y = if i < #b then b:byte(#b - i) - 48 else 0
		local sum = x + sign * y + carry
		out[size - i] = string.char(48 + sum % 10)
		carry = math.floor(sum / 10)
	end
	assert(carry >= 0, "Cash underflow")
	return trim((if carry == 1 then "1" else "") .. table.concat(out))
end

local function split(s, places)
	local i = #s - places
	if i <= 0 then return "0", tonumber(s) end
	return s:sub(1, i), tonumber(s:sub(i + 1))
end

local function shift(s)
	return if s == "0" then s else s .. "0000"
end

function Ledger.Units(cash)
	local whole = math.floor(cash)
	if whole == cash then return shift(digits(cash)) end
	assert(cash >= 0 and cash * SCALE <= SAFE, "Invalid fractional cash")
	return digits(math.round(cash * SCALE))
end

local function legacyTicks(units)
	local whole = math.floor(units)
	return combine(shift(digits(whole)), digits(math.round((units - whole) * SCALE)), 1)
end

local function ticks(state)
	return state.cashExact or legacyTicks(state.cashUnits)
end

function Ledger.Valid(state)
	local n = state.cashUnits
	if type(n) ~= "number" or not (n >= 0 and n < math.huge) then return false end
	local exact = state.cashExact
	if state.schema ~= 8 then return exact == nil end
	if type(exact) ~= "string" or #exact > 313 or not exact:match("^[1-9]%d*$") then
		return false
	end
	local whole, tail = split(exact, 4)
	return tonumber(whole) + tail / SCALE == n
end

local function write(state, value)
	local units, tail = split(value, 4)
	local projected = tonumber(units) + tail / SCALE
	assert(projected < math.huge, "Cash overflow")
	state.cashUnits = projected
	if projected > SAFE or legacyTicks(projected) ~= value then
		state.schema = 8
		state.cashExact = value
	else
		state.schema = 7
		state.cashExact = nil
	end
end

function Ledger.Set(state, dollars)
	write(state, shift(Ledger.Units(dollars)))
end

function Ledger.Credit(state, dollars)
	write(state, combine(ticks(state), shift(Ledger.Units(dollars)), 1))
end

function Ledger.Debit(state, dollars)
	local balance, price = ticks(state), shift(Ledger.Units(dollars))
	if less(balance, price) then
		local whole, tail = split(combine(price, balance, -1), 8)
		return false, tonumber(whole) + (if tail > 0 then 1 else 0)
	end
	write(state, combine(balance, price, -1))
	return true, 0
end

function Ledger.Snapshot(state)
	return ticks(state)
end

function Ledger.Change(state, prior)
	local now = ticks(state)
	local debit = less(now, prior)
	local magnitude = if debit then combine(prior, now, -1) else combine(now, prior, -1)
	local dollars, tail = split(magnitude, 8)
	return (if debit then -1 else 1) * (tonumber(dollars) + tail / 1e8)
end

-- Elapsed milliseconds times rate in units/ms. Multiply in columns so a long
-- absence cannot round away the final ticks. Existing offline factor is 1/10.
local function income(ms, rate, offline)
	if ms == 0 or rate == 0 then return "0" end
	local scaled = math.round(rate * SCALE)
	assert(scaled <= SAFE and ms >= 0 and ms % 1 == 0 and ms <= 1e12, "Invalid income")
	local s = digits(scaled)
	local carry, result = 0, ""
	for i = #s, 1, -1 do
		local n = (s:byte(i) - 48) * ms + carry
		result = string.char(48 + n % 10) .. result
		carry = math.floor(n / 10)
	end
	result = trim(digits(carry) .. result)
	return if offline then result else result .. "0"
end

function Ledger.Settle(state, ms, rate, offline)
	local earned = income(ms, rate, offline)
	if earned == "0" then return 0 end
	local balance = ticks(state)
	write(state, combine(balance, earned, 1))
	local _, priorTail = split(balance, 8)
	local whole = split(combine(earned, digits(priorTail), 1), 8)
	return tonumber(whole)
end

function Ledger.Display(state, ms, rate, pending)
	local value = combine(ticks(state), income(ms, rate, false), 1)
	local whole = split(combine(value, shift(pending or "0"), 1), 8)
	return tonumber(whole)
end

function Ledger.Earn(total, dollars)
	return combine(total, Ledger.Units(dollars), 1)
end

function Ledger.Pending(total, applied, token)
	local done = if applied and applied.token == token then applied.units else "0"
	if type(done) == "number" then
		done = digits(done)
	end
	return if less(done, total) then combine(total, done, -1) else "0"
end

function Ledger.Merge(state, total, token)
	local pending = Ledger.Pending(total, state.sessionEarned, token)
	if pending ~= "0" then
		write(state, combine(ticks(state), shift(pending), 1))
		state.sessionEarned = { token = token, units = total }
	end
end

return Ledger
