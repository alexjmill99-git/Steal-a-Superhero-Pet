-- Advisory first-clear builds, never access requirements. Aura indexes Progression.Auras
-- (0 = none). Health and critical chance are upgrade ranks. Pet is primary card damage.
-- World 1 solo model, 15 Dec. Full HP, average dodging, one Lv1 pet, no boosts.
-- Use 1.1x guardian player damage, persistent pet attacks, and fight to zero HP.
-- Aim for ~60% wins with room for several hits. Estimates from 10,000 trials each.
return {
	-- Owner: Version B. Level 10 precedes the free health lesson.
	YardCustodian = { aura = 0, power = math.ceil(require(script.Parent.Pets.Echowing).PowerAtLevel(10)), health = 0, crit = 0, pet = 1 },
	RelayMarshal = { aura = 1, power = 8.2e3, health = 3, crit = 0, pet = 1.25 }, -- S07 Lv1, 59.2%
	SunwellRegent = { aura = 1, power = 1.8e5, health = 4, crit = 0, pet = 1.5 }, -- S10 Lv1, 62.9%
	RimeAstronomer = { aura = 2, power = 4e6, health = 12, crit = 0, pet = 2 }, -- S13 Lv1, 60.4%
	FurnaceWarden = { aura = 4, power = 6e7, health = 14, crit = 3, pet = 5 }, -- S22 Lv1, 61.7%
	PurgeOverseer = { aura = 6, power = 6.2e10, health = 19, crit = 10, pet = 5 }, -- S22 Lv1, 60%
	GildedConductor = { aura = 7, power = 2.9e14, health = 27, crit = 15, pet = 8.25 }, -- S25 Lv1, 60.9%
	ButtressColossus = { aura = 8, power = 5e17, health = 31, crit = 18, pet = 8.5 }, -- S32 Lv1, 60.6%
	MeridianSeer = { aura = 8, power = 1.1e21, health = 35, crit = 22, pet = 12 }, -- S27 Lv1, 61.4%
	SpireSealkeeper = { aura = 9, power = 3.5e24, health = 40, crit = 25, pet = 14 }, -- S29 Lv1, 58.6%
}
