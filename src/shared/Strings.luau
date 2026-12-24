--!strict
--[[
	Strings
	Every UI string in one module (task 0.5), so Roblox auto-translation can pick them up and
	LocalizationService can replace them later. Controllers never hard-code UI text: they read
	Strings.<Group>.<Key>, and use Strings.format() for text with values in it.

	Placeholders use {name} and are filled by Strings.format(template, { name = value }).
	Keep every key in English sentence case; numbers and names are always passed in, never joined by hand.
]]

local function deepFreeze<T>(t: T): T
	local tbl = t :: any
	for _, value in tbl do
		if type(value) == "table" and not table.isfrozen(value) then
			deepFreeze(value)
		end
	end
	return table.freeze(tbl)
end

local Strings = {
	Common = {
		Ok = "OK",
		Cancel = "Cancel",
		Back = "Back",
		Close = "Close",
		Confirm = "Confirm",
		Loading = "Loading...",
		Owned = "Owned",
		Equipped = "Equipped",
		Equip = "Equip",
		Buy = "Buy",
		Locked = "Locked",
		Gold = "Gold",
		Premium = "Premium",
		TryAgain = "Something went wrong. Please try again.",
	},

	Roles = {
		Line = "Line infantry",
		Light = "Light infantry",
		Cavalry = "Cavalry",
		Artillery = "Artillery",
	},

	Formations = {
		Line = "Line",
		Column = "Column",
		ColumnAuto = "Column (auto)",
		Square = "Square",
		Loose = "Loose order",
		Wedge = "Wedge",
		Limbered = "Limbered",
		Unlimbered = "Unlimbered",
		Garrison = "Garrison",
	},

	-- Combat words floating over regiments (7B.20).
	Words = {
		Charge = "CHARGE!",
		Braced = "BRACED",
		Faltered = "FALTERED",
		Disordered = "DISORDERED",
		Routing = "ROUTING",
		Rallied = "RALLIED",
		Flanked = "FLANKED!",
		Enfilade = "ENFILADE!",
		InCover = "IN COVER",
	},

	-- The regiment card (7B.20), bottom left.
	Card = {
		Strength = "{n} men",
		Morale = "Morale {n}",
		Reload = "Reload",
		Loaded = "Loaded",
		InCover = "Cover",
		Flanked = "Flanked",
		Enfilade = "Enfilade",
		Disordered = "Disordered",
		Braced = "Braced",
	},

	Morale = {
		Steady = "Steady",
		Shaken = "Shaken",
		Broken = "Broken",
		Spent = "Spent",
		Charging = "Charging", -- the card while a charge runs or is locked (item 19)
		Engaged = "Engaged",
	},

	Labels = { -- name plates over regiments (bible 1.1)
		Owned = "{name}'s Regiment",
		Ai = "{n} Line",
	},

	Belt = { -- the battle HUD (docs/ui-concept)
		Follow = "Follow",
		Halt = "Halt",
		FireNow = "Fire",
		HoldFire = "Hold fire",
		Charge = "Charge",
		YourRegiment = "Your Regiment",
		OfMen = "{n}/{full}",
		Morale = "Morale",
		Reload = "Reload",
		Rest = "Click to move, drag to lay out the line",
		Size = "Regiment size",
		YourTier = "Your regiment: tier",
		EnemyTier = "Enemy: tier",
		Position = "Position",
		RestTouch = "Tap to move, press Position to lay out a line",
		PositionArmed = "Drag to lay out the line",
		PositionArmedMouse = "Drag on the ground to lay out the line. This works without the button too.",
		DragWheel = "Mouse wheel: closer or wider. Let go to send them.",
		-- Item 10: open order. "Spacing", never "square": the hollow Square is a formation of its own.
		Block = "{files} × {ranks}",
		Spacing = "Spacing {n}×",
		SpacingHint = "Wheel: spacing",
		SpacingTouch = "+ and − set the spacing",
		Reloading = "Reloading",
		ReloadingHalt = "They only reload standing still",
		TooFar = "Too far",
		TooFarCharge = "Too far to charge",
		Locked = "Locked in: orders wait until the fight is decided",
		FallBack = "Drag back to fall back",
		NoEnemy = "No enemy in front",
		OwnSide = "Stay on your side until the battle starts",
	},

	Orders = {
		Move = "Move",
		Charge = "Charge",
		Follow = "Follow",
		Halt = "Halt",
		FireNow = "Fire now",
		HoldFire = "Hold fire",
		FireAtWill = "Fire at will",
		Refill = "Refill",
		Formation = "Formation",
		HoldFacing = "Hold facing",
		Waypoint = "+ Waypoint",
		ChargePick = "Pick target",
		Run = "Run",
		Walk = "Walk",
	},

	Match = {
		Camp = "Camp",
		Deploy = "Deploy",
		Battle = "Battle",
		Results = "Results",
		NextBattleIn = "Next battle in {time}",
		DeployEndsIn = "Battle starts in {time}",
		DeployWaiting = "Set up your regiment, then press Ready",
		Ready = "Ready",
		Victory = "Victory",
		Defeat = "Defeat",
		Draw = "Draw",
		BattleTime = "{time}",
		ReadyWaiting = "Ready ✓",
		ReasonTickets = "{side} lost too many soldiers",
		ReasonRouted = "{side} broke and ran",
		ReasonTime = "Time ran out",
		ReasonPoints = "{side} won on points",
		YourSide = "Your side",
		EnemySide = "The enemy",
		Losses = "Losses: {own} of yours, {enemy} of theirs",
		RegimentDown = "Your regiment is down. It forms up at camp in {time}",
		Lasted = "The battle lasted {time}",
	},

	Lobby = { -- the field camp (docs/lobby-design.md)
		Sides = { "Red", "Blue" },
		Modes = { TakeAndHold = "Take and Hold", Standard = "Standard" },
		Maps = { Millfield = "Millfield", HillField = "Hill Field" },
		ModeAt = "{mode} at {map}",
		Vote = "Vote for the next battle",
		NextBattle = "Next battle",
		Waiting = "Waiting for players",
		Play = "Play",
		NoPlay = "Too late to join: next battle in {time}",
		PlayAgain = "You can march out again in {time}",
		Full = "Both sides are full",
		Leave = "Leave battle",
		LeaveSure = "Back to camp?",
		Yes = "Yes",
		No = "No",
		Score = "{side} {points}",
		Players = "{a} v {b} players",
		BoardTitle = "THE BATTLE",
		BoardCamp = "Next battle in {time}\nVote at the map table\nPlayers in camp: {n} of {max}",
		BoardBattle = "{mode} at {map}\nTime left {time}\n{left}\n{right}\nIn battle: {a} v {b}",
		VoteBoard = "THE VOTE",
		Won = "{side} won",
		YouWon = "Victory",
		YouLost = "Defeat",
		Draw = "Draw",
		YourKills = "Your regiment killed {n}",
		Gold = "{n}",
		Gate = "To the battle",
		Panels = { Regiment = "Regiment", Shop = "Shop", Reward = "Reward", TopKills = "Top kills" },
		Prompts = {
			Regiment = "Your regiment",
			Shop = "Quartermaster",
			Reward = "Pay chest",
			TopKills = "Most kills",
		},
	},

	Hud = {
		-- The floating team label (bible 1.1): "Player's X" in the faction color.
		RegimentLabel = "{player}'s {role}",
		AiRegimentLabel = "{role} (AI)",
		Tickets = "Tickets",
		Strength = "Strength {alive}/{total}",
		Ping = "Ping",
		-- The brass HUD (Jeremy's concept, Dec 22).
		Follow = "Follow",
		Halt = "Halt",
		Fire = "Fire",
		HaltToLoad = "Halt to load",
		HoldFire = "Hold Fire",
		Charge = "Charge",
		Run = "Run",
		Tired = "Too Tired",
		Stamina = "Stamina",
		Position = "Position",
		Cancel = "Cancel",
		Closer = "Closer",
		Wider = "Wider",
		Place = "Place",
		FallBack = "Fall Back",
		FormLine = "Form Line",
		FormSquare = "Form Square",
		FormWedge = "Form Wedge",
		FormColumn = "Form Column",
		FormStakes = "Deploy Stakes",
		FormNoStakes = "Take Up Stakes",
		-- The same on a phone's narrow plates.
		ShortLine = "Line",
		ShortSquare = "Square",
		ShortWedge = "Wedge",
		ShortColumn = "Column",
		ShortStakes = "Stakes",
		ShortNoStakes = "Pull Up",
		PositionTip = "Lay out where the line will stand.",
		FollowTip = "Your men march after you.",
		HaltTip = "Stop where they stand.",
		FireTip = "Fire a volley now.",
		HoldFireTip = "Keep them loaded until you say.",
		ChargeTip = "Run at the nearest enemy.",
		ChargeTiredTip = "Too tired to charge. Let them stand and get their wind back.",
		RunTip = "Run instead of walking. It uses stamina; standing gets it back.",
		RunOnTip = "Running. Press again to walk.",
		RunTiredTip = "Too tired to run. Let them stand and get their wind back.",
		FormLineTip = "Back into line, every musket forward.",
		FormSquareTip = "Defend against cavalry by forming a square.",
		FormWedgeTip = "Ride in a point to break a line.",
		FormStakesTip = "Plant stakes in front to stop a cavalry charge.",
		FormNoStakesTip = "Pull the stakes up before you move on.",
		FormColumnTip = "Narrow and quick on the move.",
		Men = "{n} Men",
		MyMen = "{n} of {full} men",
		Spyglass = "Spyglass",
		SpyglassKey = "Hold Shift: spyglass",
		SpyglassGround = "The spyglass works beside your officer. Press V to come down first.",
	},

	-- Take and Hold (docs/take-and-hold.md).
	Hold = {
		Gain = "+{n} every {t} s",
		GainShort = "+{n}",
		Even = "even",
		ToPoints = "first to {n}",
		ToPointsShort = "to {n}",
		Raising = "Raising your banner  {n} s",
		Lowering = "Lowering their banner  {n} s",
		Contested = "Both sides are here. The banner waits",
		Held = "Held. Your men can march on",
		BackIn = "Your regiment is back in {n} s",
		ChooseBack = "Choose where it comes back",
		Camp = "Camp",
		CampNote = "always open",
		NodeOpen = "no enemy near",
		EnemyNear = "enemy near",
		NotOurs = "not ours",
		YourPlace = "Your place",
		-- The line under the stamina bar about my pair (MyPlace's band and doing; AIService).
		PairLine = "With the {partner}: {band}, {doing}",
		Band = {
			Ahead = "Ahead",
			Even = "Even",
			Behind = "Behind",
			Swamped = "Swamped",
		},
		-- Same keys as HoldPlanner.WORDS. {who} is a regiment ("4th") or a node ("windmill").
		Doing = {
			CloseUp = "closing up on the {who}",
			Retreat = "retreating to the {who}",
			Hold = "holding ground, calling for help",
			Help = "going to help the {who}",
			Fight = "fighting the {who}",
			Take = "taking the {who}",
			Advance = "marching on the {who}",
			Stand = "standing",
			Wait = "waiting for you",
			Firing = "firing on the {who}",
			Charging = "charging the {who}",
			Marching = "marching with you",
			With = "standing with you",
		},
	},

	Camp = {
		Play = "Play",
		Barracks = "Barracks",
		Quartermaster = "Quartermaster",
		OrdersBoard = "Orders board",
		InviteFriends = "Invite friends",
		Trial = "Trial",
	},

	UnitTest = { -- the unit testing ground's panel (workspace GameMode "UnitTest")
		Title = "Unit test",
		Show = "Test",
		Hide = "Hide",
		Yours = "Yours",
		Enemy = "Enemy",
		Line = "Line",
		Light = "Light",
		Cavalry = "Cavalry",
		Riders = "Riders carry",
		Sabre = "Sabre",
		Lance = "Lance",
		Pistols = "Pistols",
		Start = "Start / Reset",
		EnemyOrders = "Enemy orders",
		stand = "Stand and fire",
		hold = "Hold fire",
		walk = "Walk at me",
		run = "Run at me",
		charge = "Charge me",
		square = "Form square",
		column = "Form column",
		line = "Line",
		CommandEnemy = "Command the enemy",
		On = "On",
		Off = "Off",
		Command = "Command",
		MineN = "Yours {n}",
		EnemyN = "Enemy {n}",
	},

	Settings = {
		Title = "Settings",
		Quality = "Quality",
		QualityAuto = "Auto",
		QualityLow = "Low",
		QualityMedium = "Medium",
		QualityHigh = "High",
		ReduceSmoke = "Reduce smoke",
		Colorblind = "Colorblind colors",
		Volume = "Volume",
		InvertCamera = "Invert camera",
	},
}

deepFreeze(Strings)

--[[
	Fills {name} placeholders. Unknown placeholders are left as they are, so a missing value
	shows up on screen instead of failing silently.
]]
local function format(template: string, values: { [string]: string | number }): string
	return (
		string.gsub(template, "{(%w+)}", function(key: string): string
			local value = values[key]
			if value == nil then
				return "{" .. key .. "}"
			end
			return tostring(value)
		end)
	)
end

return table.freeze({
	Common = Strings.Common,
	Roles = Strings.Roles,
	Formations = Strings.Formations,
	Words = Strings.Words,
	Card = Strings.Card,
	Morale = Strings.Morale,
	Belt = Strings.Belt,
	Labels = Strings.Labels,
	Orders = Strings.Orders,
	Match = Strings.Match,
	Lobby = Strings.Lobby,
	Hud = Strings.Hud,
	Hold = Strings.Hold,
	Camp = Strings.Camp,
	Settings = Strings.Settings,
	UnitTest = Strings.UnitTest,
	format = format,
})
