--!strict
-- Developer product IDs on universe 10779405190 (Steal a Superhero Pet), created through Open Cloud on
-- 2026-11-28. Source of record: world/art/cosmetics/products.json. Prices live in Shared.Progression; a product
-- is keyed by the Robux price of the band it sells, or by the item it sells. CommerceManager maps a receipt's
-- product back to its grant.
local Products = {
	-- One lift level, keyed by the band price (Progression.StationRobux).
	Lift = {
		[1] = 3737198594,
		[5] = 3737198691,
		[12] = 3737198703,
		[15] = 3737198713,
		[19] = 3737198722,
		[25] = 3737198731,
		[29] = 3737198744,
	} :: { [number]: number },
	-- Next rank of a permanent upgrade, keyed by upgrade key then band price (Progression.UpgradeRobux).
	Upgrade = {
		cash = {
			[9] = 3737198858,
			[15] = 3737198866,
			[25] = 3737198877,
			[39] = 3737198888,
			[59] = 3737198896,
		} :: { [number]: number },
		health = {
			[9] = 3737198981,
			[15] = 3737198991,
			[25] = 3737199000,
			[39] = 3737199005,
			[59] = 3737199010,
		} :: { [number]: number },
		carry = {
			[19] = 3737199523,
			[29] = 3737199541,
			[49] = 3737199553,
			[79] = 3737199571,
			[99] = 3737199582,
		} :: { [number]: number },
		crit = {
			[9] = 3737199068,
			[15] = 3737199077,
			[25] = 3737199088,
			[39] = 3737199097,
			[59] = 3737199111,
		} :: { [number]: number },
		cooldown = {
			[9] = 3737199226,
			[15] = 3737199240,
			[25] = 3737199251,
			[39] = 3737199264,
			[59] = 3737199276,
		} :: { [number]: number },
		streak = {
			[9] = 3737199401,
			[15] = 3737199411,
			[25] = 3737199420,
			[39] = 3737199428,
			[59] = 3737199435,
		} :: { [number]: number },
	},
	Trail = {
		T02 = 3737199691,
		T03 = 3737199695,
		T04 = 3737199703,
		T05 = 3737199710,
		T06 = 3737199717,
		T07 = 3737199725,
		T08 = 3737199731,
		T09 = 3737199792,
		T10 = 3737199802,
		T11 = 3737199810,
		T12 = 3737199816,
		T13 = 3737199821,
		T14 = 3737199835,
	} :: { [string]: number },
	Aura = {
		A02 = 3737200195,
		A03 = 3737200209,
		A04 = 3737200225,
		A05 = 3737200238,
		A06 = 3737200253,
		A07 = 3737200262,
		A08 = 3737200276,
		A09 = 3737200408,
		A10 = 3737200418,
		A11 = 3737200438,
		A12 = 3737200452,
		A13 = 3737200470,
		A14 = 3737200480,
	} :: { [string]: number },
	Potion = {
		health = 3737200629,
		luck = 3737200606,
		power = 3737200619,
	} :: { [string]: number },
	-- One rebirth that keeps current Power, keyed by price (Progression.RebirthSkipPrice).
	RebirthSkip = {
		[15] = 3737200637,
		[25] = 3737200651,
		[39] = 3737200669,
		[59] = 3737200680,
	} :: { [number]: number },
}

return Products
