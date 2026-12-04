--!strict
--[[
	RUN FROM MONSTERS UI v2 — Core/Trove.luau
	Lightweight resource & connection lifecycle manager. Prevents all UI memory leaks.

	Semantics:
	  - Trove:Clean()   releases every tracked item but the trove stays usable
	                      (safe to call on every modal/grid rebuild).
	  - Trove:Destroy() releases everything and permanently retires the trove;
	                      anything added afterwards is disposed immediately.
]]

export type Cleanable = RBXScriptConnection | Instance | Tween | thread | () -> () | { Destroy: (any) -> () } | { Disconnect: (any) -> () }

export type Trove = {
	_items: { any },
	_destroyed: boolean,
	Add: <T>(self: Trove, item: T) -> T,
	Connect: (self: Trove, signal: RBXScriptSignal, fn: (...any) -> ()) -> RBXScriptConnection,
	Clean: (self: Trove) -> (),
	Destroy: (self: Trove) -> (),
}

local Trove = {}
Trove.__index = Trove

function Trove.New(): Trove
	return setmetatable({
		_items = {},
		_destroyed = false,
	}, Trove) :: any
end

local function dispose(item: any)
	local t = typeof(item)
	if t == "RBXScriptConnection" then
		item:Disconnect()
	elseif t == "Instance" then
		if item:IsA("Tween") then
			pcall(function()
				item:Cancel()
			end)
		end
		item:Destroy()
	elseif t == "thread" then
		pcall(task.cancel, item)
	elseif type(item) == "function" then
		pcall(item)
	elseif type(item) == "table" then
		if type(item.Disconnect) == "function" then
			pcall(item.Disconnect, item)
		elseif type(item.Destroy) == "function" then
			pcall(item.Destroy, item)
		end
	end
end

function Trove:Add(item: any): any
	if self._destroyed then
		dispose(item)
		return item
	end
	table.insert(self._items, item)
	return item
end

function Trove:Connect(signal: RBXScriptSignal, fn: (...any) -> ()): RBXScriptConnection
	local conn = signal:Connect(fn)
	return self:Add(conn)
end

function Trove:Clean()
	for i = #self._items, 1, -1 do
		dispose(self._items[i])
	end
	table.clear(self._items)
end

function Trove:Destroy()
	if self._destroyed then
		return
	end
	self._destroyed = true
	self:Clean()
end

return Trove
