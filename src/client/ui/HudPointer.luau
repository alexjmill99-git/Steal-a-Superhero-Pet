-- Fixture review pointer. The live tutorial is driven by client/tutorial/TutorialController; this
-- component only asks it to preview a step's objective and guidance (Beam route, highlight, target
-- arrow, edge arrow) while a review fixture is on screen. The Part chevron pool, the stud-sized mark
-- and the glyph side arrow that used to live here were removed on 29 Nov 2026 (owner: no physical
-- block waypoints).
local React = require(game.ReplicatedStorage.Packages.React)
local Tutorial = require(script.Parent.Parent.tutorial.TutorialController)

return function(p)
	React.useEffect(function()
		Tutorial.SetPreview(p.step, p.progress)
		return function()
			Tutorial.SetPreview(nil)
		end
	end, { p.step, p.progress })
	return nil
end
