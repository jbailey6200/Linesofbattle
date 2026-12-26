--!strict
--[[
	MusicBank: the music by mood (docs/sound.md). Pure config. Everything is APM Music's, a library
	Roblox licenses for every game: fifes, drums and fiddles of the time where there were any, else
	marches written for films about it. Chosen by title and description; check in Studio.
	A mood's tracks take turns in a random order, with a rest between them (numbers
	in seconds). To change a tune, change its number; an empty list is silent.
]]

local SoundBank = require("./SoundBank")

export type Track = { id: string, name: string }
export type Mood = {
	loud: number, -- as SoundBank's: a volley near by is 250
	wait: number, -- before the first tune, as the mood begins
	rest: { number }, -- between tunes, from / to
	tracks: { Track },
}

local MusicBank = {}

local function track(number: string, name: string): Track
	return table.freeze({ id = "rbxassetid://" .. number, name = name }) :: any
end

local function mood(loud: number, wait: number, rest: { number }, tracks: { Track }): Mood
	return table.freeze({
		loud = loud,
		wait = wait,
		rest = table.freeze(rest),
		tracks = table.freeze(tracks),
	}) :: any
end

MusicBank.MOODS = table.freeze({
	-- Round the fire: fiddle, whistle, folk tunes.
	camp = mood(110, 2, { 8, 20 }, {
		track("9048268739", "There Must be a Volunteer"),
		track("9048268745", "There Must be a Volunteer (shorter)"),
		track("1840464918", "The Girl I Left Behind Me"),
		track("1840461308", "Over the Hills and Far Away"),
		track("1845957519", "Soldier's Joy"),
		track("1845957801", "Portsmouth Hornpipe"),
		track("1845882634", "Tin Whistle"),
	}),
	-- Forming up before the battle.
	muster = mood(100, 0, { 1, 2 }, {
		track("1842335432", "British Grenadiers, fife and drums"),
		track("1840246134", "Infantry Fife and Drum A"),
		track("1840246207", "Infantry Fife and Drum B"),
	}),
	-- The battle: quiet, under the guns, with long rests.
	battle = mood(70, 12, { 20, 45 }, {
		track("9046457633", "Armies on the March"),
		track("9046459302", "The Italian Campaign"),
		track("9046460810", "The Egyptian Campaign"),
		track("1836342097", "Marching Drums"),
		track("9040111018", "Large Scale Maneuvers"),
	}),
	-- Its last minute.
	closing = mood(95, 0, { 0, 0 }, {
		track("9046458489", "The Revolutionary Army"),
		track("9046458014", "A Desperate Venture"),
	}),
	-- After the fanfare or the sting.
	-- A campaign's scenes (UI/Film): the river at dawn; silence before the drums; the few in their way.
	dawn = mood(80, 0, { 60, 60 }, {
		track("9046457389", "Military Pantheon"),
	}),
	none = mood(0, 0, { 60, 60 }, {}),
	stand = mood(130, 0, { 60, 60 }, {
		track("9046458489", "The Revolutionary Army"),
	}),
	-- ... and a great turn of the battle for you (UI/CampaignMood).
	triumph = mood(130, 0, { 60, 60 }, {
		track("1842367914", "British Grenadiers, piccolos and drums"),
	}),
	victory = mood(110, 7, { 60, 60 }, {
		track("1842367914", "British Grenadiers, piccolos and drums"),
		track("1840172722", "Rule Britannia"),
	}),
	defeat = mood(100, 6, { 60, 60 }, {
		track("9046457389", "Military Pantheon"),
	}),
}) :: { [string]: Mood }

-- A tune's volume in a mood. Only its opening was measured, so it is moved less than a sound would be.
function MusicBank.volume(id: string, loud: number): number
	return math.clamp(SoundBank.volume(id, loud), 0.2, 0.8)
end

return MusicBank
