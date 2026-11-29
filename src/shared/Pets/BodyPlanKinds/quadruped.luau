-- BodyPlanPose motion kind 'quadruped': function(p, state, input, add). Owner: measured template (S01).
-- Uses BodyPlanCore helpers only; edit this file, not BodyPlanPose.

local Core = require(script.Parent.Parent.BodyPlanCore)
local finish = Core.finish
local quadrupedCore = Core.quadrupedCore

local function quadruped(p, state, input, add)
	local signals = quadrupedCore(p, state, input, add)
	finish(p, add, signals)
end

return quadruped
