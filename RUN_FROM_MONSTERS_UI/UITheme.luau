--!strict
--[[
	RUN FROM MONSTERS UI — UITheme.luau (Legacy Shim)
	Deprecated root entry point. Delegates directly to Core/UITheme.luau.
]]

return require(script.Parent:WaitForChild("Core"):WaitForChild("UITheme"))
