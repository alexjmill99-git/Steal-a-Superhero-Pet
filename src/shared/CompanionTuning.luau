-- Owner: independent pet casts, player-directed enemy attacks, physical dodges and plot recovery.
-- Proposal: starting values for the three launch companions.
return table.freeze({
	MaxHealth = 100,
	HealSeconds = 8,
	DodgeCooldown = 2,
	DodgeDistance = 5,
	DodgeSpeed = 26,
	OrbitRadius = 6, -- from the edge of the enemy hull
	OrbitRate = 0.98, -- radians per second
	SteeringLookahead = 0.30, -- proposal: seconds to anticipate a closing enemy
	BodyGap = 2.5, -- proposal: extra clearance for limb motion and sudden changes in mob velocity
	EngageRange = 30,
	FocusLeash = 60, -- proposal: let the owner back away while companions finish the marked fight
	PetRecovery = 0.24, -- proposal: recovery after release; MB1 also uses its own full cooldown
	TravelSpeed = 35, -- combat repositioning, and the follow speed ceiling for a walking owner
	FollowGain = 2.6, -- proposal: extra follow speed per stud of lag behind the follow slot
	FollowAccel = 70, -- proposal: studs/s² while speeding up out of combat
	FollowDecel = 120, -- proposal: studs/s² while settling into the follow slot
	FollowTurnRate = 9, -- proposal: radians per second a following pet can turn
	CombatTurnRate = 16, -- proposal: radians per second while facing a target
	WarpDistance = 48, -- proposal: a following pet this far from its owner reappears beside them
	StuckSeconds = 1.2, -- proposal: seconds without progress toward the follow slot before reappearing
	PivotHeight = 1.45, -- combat centre above walking surface
	FollowGap = 6, -- Pet 01:36–01:39: the companions trail through a reversal
	HealthBarDistance = 48,
})
