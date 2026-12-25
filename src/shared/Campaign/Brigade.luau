--!strict
--[[
	Brigade: who commands which regiments (OrderService). In the camp a player has one; a campaign battle
	may give him several (Jeremy, Dec 25: "start with one regiment but maybe you command multiple as it
	goes on"). His orders go to one of them, the active one (Player attribute RegimentId); the others keep
	doing the last thing they were told, and no bot touches them.
	Pure, so tests/Brigade.spec.luau covers it. `who` is a Player on the server.
	- write, read: the Player attribute Brigade, his regiments in the order of their buttons ("1,3"); nil
	  with one or none.
]]

local Brigade = {}

export type Commands = { [any]: { active: number, ids: { number } } }

function Brigade.new(): Commands
	return {}
end

-- Gives him these regiments (the first is the active one) in place of what he had; none: nothing.
function Brigade.give(c: Commands, who: any, ids: { number })
	c[who] = if #ids > 0 then { active = ids[1], ids = table.clone(ids) } else nil
end

function Brigade.active(c: Commands, who: any): number?
	local his = c[who]
	return if his then his.active else nil
end

function Brigade.ids(c: Commands, who: any): { number }
	local his = c[who]
	return if his then his.ids else {}
end

-- His orders go to this one from now on. False, and nothing changes, unless it is one of his.
function Brigade.select(c: Commands, who: any, id: any): boolean
	local his = c[who]
	if his == nil or type(id) ~= "number" or table.find(his.ids, id) == nil then
		return false
	end
	his.active = id
	return true
end

function Brigade.ownerOf(c: Commands, id: number): any?
	for who, his in c do
		if table.find(his.ids, id) then
			return who
		end
	end
	return nil
end

function Brigade.write(ids: { number }): string?
	return if #ids > 1 then table.concat(ids, ",") else nil
end

function Brigade.read(raw: any): { number }
	local out: { number } = {}
	if type(raw) == "string" then
		for _, part in string.split(raw, ",") do
			local id = tonumber(part)
			if id then
				table.insert(out, id)
			end
		end
	end
	return out
end

-- The one after `id` (the gamepad's one button goes round them).
function Brigade.after(ids: { number }, id: number?): number?
	local at = if id then table.find(ids, id) else nil
	return if #ids == 0 then nil elseif at == nil then ids[1] else ids[at % #ids + 1]
end

return Brigade
