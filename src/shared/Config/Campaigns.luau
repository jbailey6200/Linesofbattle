--!strict
--[[
	Campaigns (Jeremy Dec 24: "pay to unlock campaigns with the first battle being free and then a one
	time purchase per campaign"; Dec 25: "build the free one as a test"). Design: the Claude Doc
	"Lines of Battle: paid campaigns". Nothing secret: clients read it for the campaign board.

	A campaign is a short run of hand-set battles against scripted enemies. Battle 1 of every campaign
	is free; the rest open with one game pass per campaign (passId, 0 until Jeremy makes it). Each
	battle needs the one before it won. The rules are Campaign/CampaignRules, the battles
	Campaign/Scenario.

	road: where the army's road comes onto the campaign's map and leaves it. at, land: where on it a battle is,
	and what is drawn there (0 to 1 across and down; UI/CampaignMap).

	Battle fields:
	  map            a Maps/<Name> module's NAME
	  seconds        hold out this long and it is won
	  reserve        men your side may lose in all (its tickets); every one gone and it is lost
	  nodes          the map's node ids that are in play (the crossings); yours at the start
	  loseIfAllHeld  the enemy holding every one of them at once loses the battle
	  loseIfHeldFor  ... and so does his keeping any one of them this many seconds
	  goal           what the plate says to do
	  refit          where a worn regiment of yours is filled up, in words (Scenario.REFIT: its camps, and
	                 the places of a later stage)
	  after          what the result card adds to a win
	  stages         { nodes, till, goal, timer }: only these nodes can lose it until `till` s, and the
	                 plate says `goal` (and `timer`: "Fall back in 1:10") meanwhile; then the next. None: all of `nodes`, the whole battle
	  camps          where your side's wiped-out regiments come back (nil: the map's camps)
	  regiments      ids: side 1 odd, side 2 even (as LobbyRules.roster). player = yours to command
	                 (several: you switch between them, Campaign/Brigade). name: what its plate says.
	                 man: who of Config/People stands with its colours, one more than its strength. He is only
	                 drawn (Render/NamedMan): the Sim never hears of him, so he is no target and can't fall.
	                 enemy groups wait out of sight until `release` s, march to `goal` (a node id), then
	                 fight as the camp's bots do. Allies guard `post` (a node id) from its near bank.
	  stars          1 for the win; 2: lost at most `keepShare` of the reserve; 3: the bonus line

	Mine, not Jeremy's (open in the doc): names, the times and sizes of the waves, 3 stars, half pay
	on a replay. 199 R$ in the doc; nothing is sold yet (no pass, passId 0).
]]

local N, S = 0, math.pi -- facings: north is +z

local Campaigns = {}

Campaigns.LIST = table.freeze({
	{
		id = "valley_road",
		name = "The Valley Road",
		blurb = "An army in retreat, and the regiments that hold the road behind it.",
		passId = 0, -- the game pass that opens battles 2 to 5 (not made yet)
		road = { { 0.3, -0.06 }, { 0.62, 1.06 } },
		battles = {
			{
				id = "bridge",
				name = "The Crossings",
				at = { 0.27, 0.19 },
				land = "river",
				free = true,
				briefing = {
					"The army is getting away down the south road. Hold the stone bridge and the broad ford for ten minutes.",
					"If a crossing falls, take it back within a minute and a half. Lose both at once and the road is lost.",
					"Your friends can't hold the ford alone. Go where you are needed. When few of your men are left, bring them back to the hamlet and fresh ones join them.",
				},
				goal = "Hold the stone bridge and the broad ford.",
				refit = "the hamlet south of the bridge",
				after = "The last wagons are away. Fall back along the valley road.",
				map = "Rivercross",
				seconds = 10 * 60,
				reserve = 200,
				nodes = { 1, 2 }, -- Stone bridge, Broad ford
				loseIfAllHeld = true,
				loseIfHeldFor = 90,
				-- Fresh regiments come up from the hamlet behind the crossings, not from the map's far camps.
				camps = {
					{ x = -190, z = -210, facing = N },
					{ x = 190, z = -210, facing = N },
					{ x = 0, z = -300, facing = N },
				},
				regiments = {
					{ id = 1, side = 1, role = "Line", player = true, x = -190, z = -45, facing = N, post = 1 },
					{
						id = 3,
						side = 1,
						role = "Line",
						name = "Ward's Regiment",
						man = "ward",
						x = 190,
						z = -45,
						facing = N,
						post = 2,
					},
					{
						id = 5,
						side = 1,
						role = "Light",
						name = "Hale's Regiment",
						x = -105,
						z = -40,
						facing = N,
						post = 1,
					},
					-- Your side's battery, on the rise that looks down on the bridge.
					{
						id = 7,
						side = 1,
						role = "Artillery",
						strength = 20,
						arms = { gun = "gun_british" },
						formation = "Unlimbered", -- in action from the start
						x = -330,
						z = -130,
						facing = N,
					},
					-- The vanguard comes straight on.
					{
						id = 2,
						side = 2,
						role = "Line",
						strength = 27,
						x = -200,
						z = 330,
						facing = S,
						release = 1,
						goal = 1,
					},
					{
						id = 4,
						side = 2,
						role = "Line",
						strength = 27,
						x = 200,
						z = 330,
						facing = S,
						release = 1,
						goal = 2,
					},
					-- Second wave, at both: more than the ford's own regiment can stop.
					{
						id = 8,
						side = 2,
						role = "Line",
						strength = 24,
						x = -320,
						z = 560,
						facing = S,
						release = 105,
						goal = 1,
					},
					{
						id = 10,
						side = 2,
						role = "Line",
						strength = 24,
						x = 80,
						z = 560,
						facing = S,
						release = 105,
						goal = 2,
					},
					-- Third: foot at the ford and horse looking for a flank.
					{
						id = 12,
						side = 2,
						role = "Line",
						strength = 24,
						x = 320,
						z = 560,
						facing = S,
						release = 300,
						goal = 2,
					},
					{
						id = 14,
						side = 2,
						role = "Cavalry",
						strength = 14,
						x = 460,
						z = 570,
						facing = S,
						release = 300,
						goal = 2,
					},
					-- The last push, at both.
					{
						id = 16,
						side = 2,
						role = "Line",
						strength = 24,
						x = -200,
						z = 580,
						facing = S,
						release = 440,
						goal = 1,
					},
					{
						id = 18,
						side = 2,
						role = "Line",
						strength = 24,
						x = 200,
						z = 580,
						facing = S,
						release = 440,
						goal = 2,
					},
				},
				stars = {
					keepShare = 0.6,
					bonus = "neverFell", -- the enemy never raised his colours on either crossing
					bonusText = "Neither crossing ever fell",
				},
			},
			-- Two regiments of your own, too far apart to stand with both; then back to one place.
			{
				id = "rearguard",
				name = "The Rearguard",
				at = { 0.68, 0.3 },
				land = "woods",
				briefing = {
					"You command two regiments. Hold the crossroads and the sawmill for four minutes, then fall back to the lodge and hold it.",
					"Tap a regiment or its button (keys 1 and 2) and your orders go to it. The other keeps its last order.",
					"Fresh men wait behind the lodge for a regiment that comes back worn. Whoever stays in the woods is on his own.",
				},
				refit = "the camp behind the lodge",
				after = "The woods are behind you. The next village has walls worth standing behind.",
				map = "Pinewood",
				seconds = 9 * 60,
				reserve = 200,
				nodes = { 1, 2, 4 }, -- Crossroads, Sawmill, South lodge
				loseIfAllHeld = true,
				loseIfHeldFor = 60,
				stages = {
					{
						nodes = { 1, 2 },
						till = 4 * 60,
						goal = "Hold the crossroads and the sawmill.",
						timer = "Fall back in {time}",
					},
					{
						nodes = { 4 },
						till = 9 * 60,
						goal = "Fall back to the south lodge and hold it. Fresh men wait there.",
					},
				},
				camps = {
					{ x = -60, z = -450, facing = N },
					{ x = 60, z = -450, facing = N },
				},
				regiments = {
					{ id = 1, side = 1, role = "Line", player = true, x = 0, z = -30, facing = N },
					{
						id = 3,
						side = 1,
						role = "Line",
						name = "Ward's Regiment",
						man = "ward2",
						player = true,
						x = -330,
						z = -35,
						facing = N,
					},
					-- The advance guard, one at each.
					{
						id = 2,
						side = 2,
						role = "Line",
						strength = 27,
						x = 0,
						z = 390,
						facing = S,
						release = 1,
						goal = 1,
					},
					{
						id = 4,
						side = 2,
						role = "Line",
						strength = 27,
						x = -330,
						z = 390,
						facing = S,
						release = 1,
						goal = 2,
					},
					{
						id = 6,
						side = 2,
						role = "Line",
						strength = 27,
						x = -60,
						z = 460,
						facing = S,
						release = 75,
						goal = 1,
					},
					{
						id = 8,
						side = 2,
						role = "Line",
						strength = 27,
						x = -330,
						z = 460,
						facing = S,
						release = 75,
						goal = 2,
					},
					-- After the road: at the lodge.
					{
						id = 10,
						side = 2,
						role = "Line",
						strength = 30,
						x = 60,
						z = 470,
						facing = S,
						release = 200,
						goal = 4,
					},
					{
						id = 12,
						side = 2,
						role = "Line",
						strength = 30,
						x = 330,
						z = 470,
						facing = S,
						release = 200,
						goal = 4,
					},
					{
						id = 14,
						side = 2,
						role = "Line",
						strength = 30,
						x = 0,
						z = 560,
						facing = S,
						release = 290,
						goal = 4,
					},
				},
				stars = {
					keepShare = 0.6,
					bonus = "neverFell",
					bonusText = "Nothing fell while you had to hold it",
				},
			},
			-- Battles 3 to 5 are planned, not built (the doc's outline). Listed so the board can show them.
			{ id = "village", name = "The Village", at = { 0.33, 0.47 }, land = "village", planned = true },
			{ id = "ridge", name = "The Ridge", at = { 0.7, 0.6 }, land = "ridge", planned = true },
			{ id = "counter", name = "The Counter-attack", at = { 0.36, 0.77 }, land = "field", planned = true },
		},
	},
} :: { any })

function Campaigns.get(id: string): any?
	for _, c in Campaigns.LIST do
		if c.id == id then
			return c
		end
	end
	return nil
end

local function regimentOf(key: any, id: number): any?
	local campaign, battle = string.match(if type(key) == "string" then key else "", "^(.-)/(.+)$")
	local def = if campaign and battle then Campaigns.battle(campaign, battle) else nil
	for _, r in if def then def.regiments or {} else {} do
		if r.id == id then
			return r
		end
	end
	return nil
end

-- The name a battle gives one of its regiments, by "campaign/battle" and id; nil: it goes by its number.
function Campaigns.regimentName(key: any, id: number): string?
	local r = regimentOf(key, id)
	return if r then r.name else nil
end

-- Who of Config/People stands with its colours, if anybody.
function Campaigns.man(key: any, id: number): string?
	local r = regimentOf(key, id)
	return if r then r.man else nil
end

-- The battle and its number in the campaign.
function Campaigns.battle(campaignId: string, battleId: string): (any?, number?)
	local c = Campaigns.get(campaignId)
	for i, b in if c then c.battles else {} do
		if b.id == battleId then
			return b, i
		end
	end
	return nil, nil
end

return Campaigns
