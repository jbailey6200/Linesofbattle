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
}

ContextBar.ORDER = { "FireNow", "HoldFire", "Halt", "Charge", "Formation", "Follow", "Waypoint", "HoldFacing" }

local CYCLE: { [string]: { string } } = {
	-- One formation a unit, the brass HUD's G plate (Jeremy Dec 22): press for it, again for the line.
	Line = { "Line", "Square" },
	Light = {}, -- its plate is the stakes
	Cavalry = { "Line", "Wedge" },
	Artillery = {},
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
			enabled = v.canOrder and not guns and v.formation ~= "Square",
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
	}
	return list
end

return ContextBar
