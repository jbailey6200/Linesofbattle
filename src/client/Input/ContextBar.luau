--!strict
--[[
	ContextBar model (bible 9.2, 9.3): which buttons the bar shows and how each reads, from the
	player's regiment and the input machine. Pure, so Lune tests it; HudController draws it.
	Buttons, in order (PC keys: F H X C G Z): Fire now, Hold fire / Fire at will, Halt,
	Charge, Formation (shows the next one), Follow, + Waypoint, Hold facing.
]]

local ContextBar = {}

export type Button = {
	id: string, -- the InputMachine button name
	label: string,
	on: boolean, -- drawn highlighted (armed or toggled on)
	enabled: boolean,
	arg: any?, -- passed to InputMachine.button
}

export type View = {
	role: string,
	formation: string,
	holdFire: boolean,
	arms: { [string]: string }?, -- what it carries (Config/Arms ids by slot), and each one's tier
	armTiers: { [string]: number }?,
	following: boolean,
	holdFacing: boolean,
	chargeArmed: boolean,
	waypointArmed: boolean,
	canOrder: boolean, -- not Broken or Spent
	positionArmed: boolean?, -- touch: the Position button is lit
	chargeReady: boolean?, -- an enemy man within charge reach (item 19)
	locked: boolean?, -- locked into a charge: orders wait
	marching: boolean?, -- moving (the phone dial's Follow becomes Halt)
	inRange: boolean?, -- an enemy man within musket range (the dial's Fire lit)
	stakes: boolean?, -- light infantry: its row is planted
	staking: boolean?, -- ... or being planted or taken up
	fallBack: boolean?, -- locked and 3 s into the fight: falling back works
	running: boolean?, -- ordered to run (Pace, Dec 22); else they walk
	mortar: boolean?, -- guns: a mortar battery
	carried: boolean?, -- ... small enough for its crew to carry (GunNames.CARRIED)
	canister: boolean?, -- guns: canister is ordered, else round shot
	changing: boolean?, -- changing formation (guns: limbering up or unlimbering)
	stamina: number?, -- 0..100; under STAMINA_MIN they can't run or charge
}

-- Under this much stamina a regiment can't run or charge (Balance.stamina.minRun).
ContextBar.STAMINA_MIN = 25

ContextBar.ORDER = { "FireNow", "HoldFire", "Halt", "Charge", "Formation", "Follow", "Waypoint", "HoldFacing", "Run" }

-- Too tired to run or charge (a regiment that is running may always slow to the walk).
function ContextBar.tired(v: View): boolean
	return (v.stamina or 100) < ContextBar.STAMINA_MIN
end

local CYCLE: { [string]: { string } } = {
	-- One formation a unit, the brass HUD's G plate (Jeremy Dec 22): press for it, again for the line.
	Line = { "Line", "Square" },
	Light = {}, -- its plate is the stakes
	Cavalry = { "Line", "Wedge" },
	Artillery = { "Limbered", "Unlimbered" },
}

-- The formation Tab / the Formation button moves to next.
function ContextBar.nextFormation(role: string, current: string): string?
	local list = CYCLE[role] or {}
	if #list == 0 then
		return nil
	end
	local i = table.find(list, current) or 0
	return list[i % #list + 1]
end

function ContextBar.buttons(v: View, strings: any): { Button }
	local s = strings.Orders
	local guns = v.role == "Artillery"
	local nextFormation = ContextBar.nextFormation(v.role, v.formation)
	local f = strings.Formations
	local light = v.role == "Light"
	local list: { Button } = {
		{ id = "FireNow", label = s.FireNow, on = false, enabled = v.canOrder and v.role ~= "Cavalry" },
		{
			id = "HoldFire",
			label = if v.holdFire then s.FireAtWill else s.HoldFire,
			on = v.holdFire,
			enabled = v.canOrder and v.role ~= "Cavalry",
			arg = not v.holdFire,
		},
		{ id = "Halt", label = s.Halt, on = false, enabled = v.canOrder },
		{
			id = "Charge",
			label = if v.chargeArmed then s.ChargePick else s.Charge,
			on = v.chargeArmed,
			enabled = v.canOrder and v.formation ~= "Square" and not ContextBar.tired(v),
		},
		{
			id = "Formation",
			label = if light
				then (if v.stakes then strings.Hud.FormNoStakes else strings.Hud.FormStakes)
				elseif nextFormation then f[nextFormation] or nextFormation
				else s.Formation,
			on = light and v.staking == true,
			enabled = v.canOrder and (light or nextFormation ~= nil),
			arg = if light then (if v.stakes then "NoStakes" else "Stakes") else nextFormation,
		},
		{ id = "Follow", label = s.Follow, on = v.following, enabled = v.canOrder, arg = not v.following },
		{ id = "Waypoint", label = s.Waypoint, on = v.waypointArmed, enabled = v.canOrder },
		{ id = "HoldFacing", label = s.HoldFacing, on = v.holdFacing, enabled = v.canOrder, arg = not v.holdFacing },
		{
			id = "Run",
			label = if v.running then s.Walk else s.Run,
			on = v.running == true,
			enabled = v.canOrder and (v.running == true or not ContextBar.tired(v)),
			arg = not v.running,
		},
	}
	if guns then
		for i, b in list do
			if b.id == "FireNow" or b.id == "Charge" then -- their keys pick the load
				local round = b.id == "FireNow"
				list[i] = {
					id = if round then "Round" else "Canister",
					label = if round then strings.Hud.Round else strings.Hud.Canister,
					on = (v.canister == true) ~= round,
					enabled = v.canOrder,
				}
			end
		end
	end
	if v.mortar then -- one load, and all but the small one stay where they are
		for i = #list, 1, -1 do
			local id = list[i].id
			local moves = id == "Formation" or id == "Follow"
			if id == "Canister" or id == "Run" or (moves and not v.carried) then
				table.remove(list, i)
			elseif id == "Formation" then
				list[i].label = if nextFormation == "Limbered" then strings.Hud.FormCarry else strings.Hud.FormSetDown
			end
		end
	end
	return list
end

return ContextBar
