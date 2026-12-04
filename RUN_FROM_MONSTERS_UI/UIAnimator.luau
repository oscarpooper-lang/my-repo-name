--!strict
--[[
	RUN FROM MONSTERS UI — UIAnimator.luau (Legacy Shim)
	Deprecated root entry point. Delegates directly to Core/UIAnimator.luau.
]]

return require(script.Parent:WaitForChild("Core"):WaitForChild("UIAnimator"))
