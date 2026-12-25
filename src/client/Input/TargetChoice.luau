--!strict
--[[
	TargetChoice (Dec 24, Jeremy: "a 'select' or 'target' button over enemy units when you press the
	fire or charge button"). Pure, so Lune tests it; InputController feeds it and UI/TargetButtons
	draws the buttons.

	A press of Fire, Charge, Round or Canister looks at the enemies in reach for it (nearest first):
	  none          -> "none"  (the caller shows its "too far" / "no enemy" hint)
	  one           -> "act" at him at once
	  two or more   -> "choose": a Target button over each, for WINDOW seconds
	The same button again while the buttons are up -> "act" at the nearest, so nobody in a hurry is
	stuck choosing. Another button, or the window running out, puts the buttons away. A tap on a
	button -> pick(id) gives back the action to take at him.
]]

local TargetChoice = {}

TargetChoice.WINDOW = 6 -- seconds the buttons stay up

export type Action = "Fire" | "Charge" | "Round" | "Canister"
export type Enemy = { id: number, gap: number }
export type State = { action: Action?, ids: { number }, closesAt: number }
export type Result = { kind: "none" | "act" | "choose", action: Action, targetId: number?, ids: { number }? }

function TargetChoice.new(): State
	return { action = nil, ids = {}, closesAt = 0 }
end

-- The enemies within `reach` (studs from my front to their nearest man), nearest first.
function TargetChoice.inReach(enemies: { Enemy }, reach: number): { number }
	local list: { Enemy } = {}
	for _, e in enemies do
		if e.gap <= reach then
			table.insert(list, e)
		end
	end
	table.sort(list, function(a: Enemy, b: Enemy): boolean
		return a.gap < b.gap
	end)
	local ids: { number } = {}
	for _, e in list do
		table.insert(ids, e.id)
	end
	return ids
end

-- A mortar's enemies as the server lists them (BattleService MortarMarks, "4,7s"): their ids, closest first, and
-- which of them only friendly units can see.
function TargetChoice.marks(text: any): ({ number }, { [number]: boolean })
	local ids: { number }, spotted: { [number]: boolean } = {}, {}
	for id, friends in string.gmatch(if type(text) == "string" then text else "", "(%d+)(s?)") do
		local n = tonumber(id) :: number
		table.insert(ids, n)
		spotted[n] = if friends == "s" then true else nil
	end
	return ids, spotted
end

-- Are the buttons up now?
function TargetChoice.open(s: State, now: number): boolean
	if s.action ~= nil and now >= s.closesAt then
		TargetChoice.close(s)
	end
	return s.action ~= nil
end

function TargetChoice.close(s: State)
	s.action = nil
	s.ids = {}
end

-- A press of `action` with these enemies in reach (nearest first).
function TargetChoice.press(s: State, action: Action, ids: { number }, now: number): Result
	local again = TargetChoice.open(s, now) and s.action == action
	TargetChoice.close(s)
	if #ids == 0 then
		return { kind = "none", action = action }
	end
	if again or #ids == 1 then
		return { kind = "act", action = action, targetId = ids[1] }
	end
	s.action = action
	s.ids = table.clone(ids)
	s.closesAt = now + TargetChoice.WINDOW
	return { kind = "choose", action = action, ids = s.ids }
end

-- A tap on the button over enemy `id`: the action to take at him (nil if the buttons are gone).
function TargetChoice.pick(s: State, id: number, now: number): Action?
	if not TargetChoice.open(s, now) or table.find(s.ids, id) == nil then
		return nil
	end
	local action = s.action
	TargetChoice.close(s)
	return action
end

return TargetChoice
