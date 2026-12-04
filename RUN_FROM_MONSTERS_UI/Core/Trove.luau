--!strict
--[[
	RUN FROM MONSTERS UI v2 — Core/Trove.luau
	Lightweight resource & connection lifecycle manager. Prevents all UI memory leaks.
]]

export type Cleanable = RBXScriptConnection | Instance | Tween | thread | () -> () | { Destroy: (any) -> () } | { Disconnect: (any) -> () }

export type Trove = {
	_items: { any },
	_cleaned: boolean,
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
		_cleaned = false,
	}, Trove) :: any
end

function Trove:Add(item: any): any
	if self._cleaned then
		if typeof(item) == "RBXScriptConnection" then
			item:Disconnect()
		elseif typeof(item) == "Instance" then
			item:Destroy()
		elseif type(item) == "function" then
			item()
		elseif type(item) == "table" and type(item.Destroy) == "function" then
			item:Destroy()
		end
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
	if self._cleaned then
		return
	end
	self._cleaned = true
	for i = #self._items, 1, -1 do
		local item = self._items[i]
		local t = typeof(item)
		if t == "RBXScriptConnection" then
			item:Disconnect()
		elseif t == "Instance" then
			if item:IsA("Tween") then
				item:Cancel()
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
	table.clear(self._items)
end

function Trove:Destroy()
	self:Clean()
end

return Trove
