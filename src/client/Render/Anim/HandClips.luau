--!strict
--[[
	HandClips (Dec 25): a foot soldier with an infantry sabre (WeaponStats `hand`). When the fight reaches
	him, or he charges, he slings his musket, draws and plays the sabre's twin of each musket clip (HandKeys,
	made in tools/anim/hand.py: same length and moment of contact, so BrawlClips picks them the same way);
	afterwards he sheathes it, which is the draw played backwards. Pure, so Lune tests it.
]]

local HandClips = {}

HandClips.TWINS = (
	{
		charge = "hand_charge",
		guard = "hand_guard",
		thrust = "hand_cut",
		butt = "hand_stab",
		parry = "hand_parry",
		hit = "hand_hit",
	} :: any
) :: { [string]: string }
HandClips.DRAW = 0.6 -- seconds
HandClips.GRASP = 0.14 -- seconds into the draw his fist closes on the hilt

-- since: when he began to draw or sheathe. wants: what he is doing about it.
export type Hand = { wants: boolean, since: number }

function HandClips.new(): Hand
	return { wants = false, since = -math.huge }
end

--[[
	What he plays in place of clip `name` at `u`, and whether the sabre is in his fist (else it hangs at his
	hip and the musket is his). A blow or a parry doesn't wait for the draw: that would leave it unseen.
]]
function HandClips.clip(hand: Hand, name: string, u: number, now: number): (string, number, boolean)
	-- (A part in a paired scene, Bouts, is made for the sabre already.)
	local twin: string? = HandClips.TWINS[name] or (if string.sub(name, 1, 5) == "hand_" then name else nil)
	local wants = twin ~= nil
	if hand.wants ~= wants then
		-- Turned round half way through, he goes back from where he is.
		local done = math.clamp((now - hand.since) / HandClips.DRAW, 0, 1)
		hand.wants, hand.since = wants, now - (1 - done) * HandClips.DRAW
	end
	local t = now - hand.since
	if wants then
		if t < HandClips.DRAW and (name == "charge" or name == "guard" or name == "hand_scene_guard") then
			return "hand_draw", t / HandClips.DRAW, t >= HandClips.GRASP
		end
		return twin :: string, u, true
	end
	if t < HandClips.DRAW then
		return "hand_draw", 1 - t / HandClips.DRAW, HandClips.DRAW - t >= HandClips.GRASP
	end
	return name, u, false
end

return HandClips
