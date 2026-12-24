--!strict
--[[
	Tester (Config/Economy TESTER_FREE): who has every catalog item for nothing while the game is being
	tested. Anyone in Studio; in a live server the place's owner only (his own place: the user who made it;
	a group's: its rank 255). Everyone else is an ordinary player.
	What a tester has is worked out each time it is asked for, and never written to a profile: his saved
	`owned` holds only what he bought or earned. A look he saves with borrowed pieces stays saved, and is worn
	with free pieces in their place if he stops being a tester (Lobby/Wardrobe).
	Pure: DataService passes in where this is running, so the Lune specs run it.
]]

export type Place = {
	on: boolean, -- Economy.TESTER_FREE
	studio: boolean,
	ordinary: boolean?, -- Studio only: the Workspace attribute DevOrdinary
	creatorType: string, -- "User" | "Group"
	creatorId: number,
}

local Tester = {}

Tester.OWNER_RANK = 255

-- rank: his rank in the place's group (only asked for when a group owns the place).
function Tester.is(place: Place, userId: number, rank: () -> number): boolean
	if not place.on then
		return false
	end
	if place.studio then
		return place.ordinary ~= true
	end
	if place.creatorId <= 0 then
		return false
	end
	if place.creatorType == "Group" then
		local ok, r = pcall(rank)
		return ok and r == Tester.OWNER_RANK
	end
	return place.creatorType == "User" and userId == place.creatorId
end

-- What the rules may count as owned: his own items or, for a tester, every id of the catalog. Always read
-- ownership through this; the table is a new one for a tester, so writing to it can't reach his profile.
function Tester.owned(tester: boolean, owned: { [string]: boolean }, ids: { string }): { [string]: boolean }
	if not tester then
		return owned
	end
	local all = table.clone(owned)
	for _, id in ids do
		all[id] = true
	end
	return all
end

return table.freeze(Tester)
