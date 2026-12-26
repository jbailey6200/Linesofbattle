--!strict
--[[
	NamedClips: what a named man does with his regiment (Render/NamedMan; Jeremy, Dec 26, of Ward: "Maybe he
	can't die and is added to the 40"): where he stands, and which clip he plays. Pure, so Lune tests it.
	- He stands before the colours (nobody fires through him there: the bearers have no muskets), and in the
	  middle of a square.
	- He waves his men on when they step off, points and shouts as a charge begins and runs in with them,
	  lifts his sword as they are nearly loaded and cuts it down with each volley, calls to them at a change
	  of formation, cheers when it is won. Else his sword is at the carry.
	- Hand to hand he fights whoever comes near, and is never hurt.
	- With nobody left he goes back toward camp, and comes back with the fresh men.
	Clips: tools/anim/officer.py (OfficerKeys), the fight's from HandKeys.
]]

local NamedClips = {}

NamedClips.AHEAD = 3.2 -- studs before the colours
NamedClips.IN_SQUARE = 2.5 -- ... behind them, inside a square
NamedClips.REACH = 9 -- studs at which he turns on an enemy, hand to hand
NamedClips.RAISE_AT = 0.9 -- of the loading done: his sword goes up
NamedClips.HOLD_UP = 3 -- seconds he keeps it up without a volley
NamedClips.WAVE_EVERY = 12 -- seconds between two waves
NamedClips.LEAVES = 6 -- seconds he is seen going back when his regiment is gone
NamedClips.SECONDS = {
	hand_off_carry = 5.2,
	hand_off_raise = 1.6,
	hand_off_fire = 1.35,
	hand_off_point = 2.7,
	hand_off_wave = 2.8,
	hand_off_call = 2.6,
	hand_off_cheer = 1.05,
	hand_charge = 0.62,
	hand_guard = 2,
	hand_cut = 1.05,
	hand_stab = 1.3,
	hand_parry = 0.72,
} :: { [string]: number }
-- His fight: one thing after another, over and over.
NamedClips.FIGHT = {
	{ clip = "hand_guard", seconds = 0.7 },
	{ clip = "hand_cut", seconds = 1.05 },
	{ clip = "hand_guard", seconds = 0.5 },
	{ clip = "hand_parry", seconds = 0.72 },
	{ clip = "hand_stab", seconds = 1.3 },
}

-- What his regiment does now. pose: Poses.choose's word; loaded: share of the loading done.
export type Seen = {
	pose: string,
	loaded: number,
	firedAt: number,
	formation: string,
	moving: boolean, -- he himself walks or runs
	marching: boolean, -- his regiment does
	won: boolean,
	near: boolean, -- an enemy within REACH, hand to hand
}
export type Man = {
	act: string?, -- a clip played through once
	actAt: number,
	pose: string,
	firedAt: number,
	formation: string?,
	marching: boolean,
	wavedAt: number,
	upAt: number?, -- his sword is up for the volley since then
	fightAt: number?,
}

function NamedClips.new(): Man
	return {
		act = nil,
		actAt = -math.huge,
		pose = "stand",
		firedAt = -math.huge,
		formation = nil,
		marching = false,
		wavedAt = -math.huge,
		upAt = nil,
		fightAt = nil,
	}
end

--[[
	His place from the regiment's front middle, as Formations has the men's (x along the front, z behind it):
	before its colours at (cx, cz).
]]
function NamedClips.place(formation: string, cx: number, cz: number): (number, number)
	if formation == "Square" then
		return cx, cz + NamedClips.IN_SQUARE
	end
	return cx, cz - NamedClips.AHEAD
end

local function begin(m: Man, clip: string, now: number)
	m.act, m.actAt = clip, now
end

-- His clip and u (0 to 1) now, and whether his legs are left to his walk.
function NamedClips.step(m: Man, s: Seen, now: number): (string, number, boolean)
	local first = m.formation == nil
	local charging, was = s.pose == "charge", m.pose == "charge"
	if s.near or s.pose == "melee" then
		m.act, m.upAt = nil, nil
	elseif not first then
		if charging and not was then
			begin(m, "hand_off_point", now)
			m.upAt = nil
		elseif s.firedAt > m.firedAt then
			if not charging then
				begin(m, "hand_off_fire", now)
			end
			m.upAt = nil
		elseif s.formation ~= m.formation and not charging then
			begin(m, "hand_off_call", now)
		elseif s.marching and not m.marching and not charging and now - m.wavedAt >= NamedClips.WAVE_EVERY then
			begin(m, "hand_off_wave", now)
			m.wavedAt = now
		end
	end
	m.pose, m.firedAt, m.formation, m.marching = s.pose, math.max(s.firedAt, m.firedAt), s.formation, s.marching

	if s.near then
		m.fightAt = m.fightAt or now
		local total = 0
		for _, f in NamedClips.FIGHT do
			total += f.seconds
		end
		local t = (now - m.fightAt :: number) % total
		for _, f in NamedClips.FIGHT do
			if t < f.seconds then
				return f.clip, math.clamp(t / NamedClips.SECONDS[f.clip], 0, 1), s.moving
			end
			t -= f.seconds
		end
	end
	m.fightAt = nil
	if s.won then
		return "hand_off_cheer", (now / NamedClips.SECONDS.hand_off_cheer) % 1, s.moving
	end
	local act = m.act
	if act then
		local u = (now - m.actAt) / NamedClips.SECONDS[act]
		if u < 1 then
			return act, math.max(u, 0), s.moving
		end
		m.act = nil
	end
	if s.pose == "melee" then
		return "hand_guard", (now / NamedClips.SECONDS.hand_guard) % 1, s.moving
	elseif charging then
		return "hand_charge", (now / NamedClips.SECONDS.hand_charge) % 1, s.moving
	end
	-- Loaded, or nearly: up it goes, and stays up until they fire or he tires of it.
	local ready = not s.marching
		and (s.pose == "makeReady" or s.pose == "present" or (s.pose == "reload" and s.loaded >= NamedClips.RAISE_AT))
	if not ready then
		m.upAt = nil
	else
		m.upAt = m.upAt or now
		local up = now - m.upAt :: number
		if up < NamedClips.HOLD_UP then
			return "hand_off_raise", math.clamp(up / NamedClips.SECONDS.hand_off_raise, 0, 1), s.moving
		end
	end
	return "hand_off_carry", (now / NamedClips.SECONDS.hand_off_carry) % 1, s.moving
end

return NamedClips
