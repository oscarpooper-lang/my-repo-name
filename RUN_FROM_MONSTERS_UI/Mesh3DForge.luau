--!strict
--[[
	RUN FROM MONSTERS UI — Mesh3DForge.luau
	Slim facade combining Mesh3D/GeometryBuilders (procedural 3D geometry) with
	Mesh3D/ViewportPool (viewport pooling, 30 Hz off-focus spin throttle, and
	static-pose freezing for inactive shop previews).
]]

local Mesh3D = script.Parent:WaitForChild("Mesh3D")
local GeometryBuilders = require(Mesh3D:WaitForChild("GeometryBuilders"))
local ViewportPool = require(Mesh3D:WaitForChild("ViewportPool"))

export type AssemblyState = GeometryBuilders.AssemblyState
export type IconKind = GeometryBuilders.IconKind
export type PanelVariant = GeometryBuilders.PanelVariant
export type AssemblyHandle = GeometryBuilders.AssemblyHandle
export type PanelOptions = GeometryBuilders.PanelOptions
export type ButtonOptions = GeometryBuilders.ButtonOptions
export type MeterOptions = GeometryBuilders.MeterOptions

local Forge = {}

Forge.ViewportPool = ViewportPool
Forge.CreateViewport = ViewportPool.Acquire
Forge.GetWorldModel = GeometryBuilders.GetWorldModel
Forge.SetCamera = GeometryBuilders.SetCamera
Forge.Screw = GeometryBuilders.Screw
Forge.BeveledFrame = GeometryBuilders.BeveledFrame
Forge.CornerReinforcements = GeometryBuilders.CornerReinforcements
Forge.EnergyChannel = GeometryBuilders.EnergyChannel

Forge.MakePanelAssembly = GeometryBuilders.MakePanelAssembly
Forge.MakeButtonAssembly = GeometryBuilders.MakeButtonAssembly
Forge.MakeIcon = GeometryBuilders.MakeIcon
Forge.MakeMeterAssembly = GeometryBuilders.MakeMeterAssembly
Forge.MakeAbilitySlot = GeometryBuilders.MakeAbilitySlot
Forge.GetCachedIcon = GeometryBuilders.GetCachedIcon
Forge.ReleaseToCache = GeometryBuilders.ReleaseToCache

function Forge.AttachIdleSpin(handle: AssemblyHandle, speedDegPerSec: number?, focused: boolean?)
	return ViewportPool.RegisterSpin(handle.Viewport, speedDegPerSec or 30, focused)
end

function Forge.FreezeInactivePreviews(activeHandle: AssemblyHandle?)
	ViewportPool.FreezeInactive(if activeHandle then activeHandle.Viewport else nil)
end

function Forge.DestroyAll()
	ViewportPool.DestroyAll()
	GeometryBuilders.DestroyAll()
end

return Forge
