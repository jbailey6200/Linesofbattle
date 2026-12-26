--!strict
--[[
	Seen: what a player has already looked at, so a "!" or a guide doesn't come back every visit. Pure
	(Lune and Roblox); the profile keeps it (Lobby/Profile), DataService changes it (the Seen remote).
	- fresh: weapons that came out of a pack and haven't been looked at. A pack adds them (PackRules.open).
	- seen: the finishes earned with stars that have been looked at, and the guides that have been shown.
]]

local Arms = require("../Config/Arms")

export type Set = { [string]: boolean }

local Seen = {}

Seen.GUIDES = table.freeze({ packs = "guide_packs", arms = "guide_arms" }) -- the three-step card, by shop and Arms tab
Seen.MOST = 40 -- ids in one request

local function finish(id: any): boolean
	local item = if type(id) == "string" then Arms.get(id) else nil
	return item ~= nil and item.slot == "finish"
end

local function guide(id: any): boolean
	return id == Seen.GUIDES.packs or id == Seen.GUIDES.arms
end

-- He has looked at these (whatever the client sent): written into data. True if anything changed.
function Seen.look(data: { fresh: Set, seen: Set }, ids: any): boolean
	if type(ids) ~= "table" then
		return false
	end
	local changed = false
	for i = 1, math.min(#ids, Seen.MOST) do
		local id = ids[i]
		if type(id) ~= "string" then
			continue
		end
		if data.fresh[id] then
			data.fresh[id] = nil
			changed = true
		end
		if (finish(id) or guide(id)) and not data.seen[id] then
			data.seen[id] = true
			changed = true
		end
	end
	return changed
end

-- What was saved, with anything that isn't one of the game's ids left out.
function Seen.repair(fresh: any, seen: any): (Set, Set)
	local a: Set, b: Set = {}, {}
	for id, v in if type(fresh) == "table" then fresh else {} do
		if v == true and type(id) == "string" and Arms.get(id) ~= nil then
			a[id] = true
		end
	end
	for id, v in if type(seen) == "table" then seen else {} do
		if v == true and (finish(id) or guide(id)) then
			b[id] = true
		end
	end
	return a, b
end

return Seen
