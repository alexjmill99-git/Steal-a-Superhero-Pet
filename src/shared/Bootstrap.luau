--!strict

export type Component<Context> = {
	Init: (Context) -> (),
	Start: () -> (),
}

-- Complete every Init before any component can start accepting work.
local function run<Context>(components: { Component<Context> }, context: Context)
	for _, component in components do
		component.Init(context)
	end

	for _, component in components do
		component.Start()
	end
end

return run
