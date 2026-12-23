--!strict
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local AIPolicy = require("../src/shared/Sim/AIPolicy")
local Arcs = require("../src/shared/Sim/Arcs")
local Battle = require("../src/shared/Sim/Battle")
local Charge = require("../src/shared/Sim/Charge")
local Fixtures = require("./lib/Fixtures")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- The horse's old rule (ai.horse.engagedPrey): steady line foot in a firefight with ours counts as prey.
-- Off since Dec 23 (light infantry: the horse's job is light in the open and foot that can't square).
local function withEngaged(fn: () -> ())
	local was = B :: any
	local copy = table.clone(was)
	copy.ai = table.clone(was.ai)
	copy.ai.horse = table.clone(was.ai.horse)
	copy.ai.horse.engagedPrey = true
	B = copy
	local ok, err = pcall(fn)
	B = was
	if not ok then
		error(err, 0)
	end
end
-- (Balance ships chargeEvenShare 0 since Dec 23: an Even pair charges only guns and close flanks.
-- These specs test the share rule itself, so they run it at the old 0.2.)
local function withEvenShare(b: any): any
	local copy = table.clone(b)
	copy.ai = table.clone(b.ai)
	copy.ai.foot = table.clone(b.ai.foot)
	copy.ai.foot.chargeEvenShare = 0.2
	return copy
end

-- A battle where the listed sides are AI generals. Returns the state and the planners by side.
local function battle(
	specs: { any },
	aiSides: { number },
	seed: number?,
	balance: any?
): (any, { [number]: AIPlanner.Planner })
	local planners: { AIPlanner.Planner } = {}
	local bySide: { [number]: AIPlanner.Planner } = {}
	for _, side in aiSides do
		local p = AIPlanner.new(side, seed or 1)
		p.log = {}
		table.insert(planners, p)
		bySide[side] = p
	end
	local state =
		Battle.new({ seed = seed or 1, balance = balance or B, regiments = specs, ai = AIPlanner.hook(planners) })
	return state, bySide
end

local function run(state: any, seconds: number, until_: ((any) -> boolean)?)
	for _ = 1, math.round(seconds / B.tickSeconds) do
		Battle.step(state)
		if until_ and until_(state) then
			return
		end
	end
end

local function line(id: number, side: number, x: number, z: number, facing: number, extra: { [string]: any }?): any
	local s: { [string]: any } = { id = id, side = side, strength = 80, x = x, z = z, facing = facing }
	for k, v in extra or {} do
		s[k] = v
	end
	return s
end

return function(t: TestKit.Kit)
	t.describe("AI general (7.8)", function()
		t.it("advances on the enemy, stops at about 0.8 × effective range and engages it", function()
			local state, ai = battle({ line(1, 1, 0, 0, 0, { holdFire = true }), line(2, 2, 0, 500, math.pi) }, { 2 })
			run(state, 90)
			local r = Battle.regiment(state, 2) :: any
			local enemy = Battle.regiment(state, 1) :: any
			local d = RegimentSim.distance(r.x, r.z, enemy.x, enemy.z)
			t.expect(d).toBeLessThan(150)
			t.expect(d).toBeGreaterThan(90)
			t.expect(r.assignedTargetId).toBe(1)
			t.expect(AIPlanner.actionOf(ai[2], 2)).toBe("EngageTarget")
		end)

		t.it(
			"forms square when cavalry rides at its front within charge reach, and leaves once it rides off",
			function()
				local state, ai = battle({
					line(1, 1, 0, 0, 0, { role = "Cavalry", strength = 40 }),
					line(2, 2, 0, 150, math.pi, { holdFire = true }),
				}, { 2 })
				run(state, 2)
				Battle.order(state, 1, { kind = "Move", x = 0, z = 60, facing = 0 })
				run(state, 20, function(s: any): boolean
					return (Battle.regiment(s, 2) :: any).formation == "Square"
				end)
				local r = Battle.regiment(state, 2) :: any
				t.expect(r.formation).toBe("Square")
				local horse = Battle.regiment(state, 1) :: any
				t.expect(RegimentSim.distance(horse.x, horse.z, r.x, r.z)).toBeLessThan(85)
				-- The horse rides off 300 studs: the square opens up again.
				Battle.order(state, 1, { kind = "Move", x = 0, z = -250, facing = math.pi })
				run(state, 60, function(s: any): boolean
					return (Battle.regiment(s, 2) :: any).formation == "Line"
				end)
				t.expect(r.formation).toBe("Line")
			end
		)

		t.it("stays below 35% strength (troops stay till they're gone, Dec 22)", function()
			local state, ai = battle({ line(1, 1, 0, 0, 0, { holdFire = true }), line(2, 2, 0, 140, math.pi) }, { 2 })
			local r = Battle.regiment(state, 2) :: any
			for slot = 1, 56 do
				RegimentSim.kill(r, slot)
			end
			run(state, 30)
			t.expect(AIPlanner.actionOf(ai[2], 2) ~= "Withdraw").toBe(true)
			t.expect(r.z).toBeLessThan(150)
		end)

		t.it("withdraws below 35% strength (when not in melee) with ai.withdrawOnLosses on", function()
			local on = Fixtures.balanceWith({ ai = { withdrawOnLosses = true } })
			local state, ai = battle(
				{ line(1, 1, 0, 0, 0, { holdFire = true }), line(2, 2, 0, 140, math.pi) },
				{ 2 },
				nil,
				on
			)
			local r = Battle.regiment(state, 2) :: any
			for slot = 1, 56 do
				RegimentSim.kill(r, slot)
			end
			run(state, 8)
			t.expect(AIPlanner.actionOf(ai[2], 2)).toBe("Withdraw")
			run(state, 10)
			t.expect(r.z).toBeGreaterThan(160) -- going away from the enemy at z 0
		end)

		t.it(
			"Even, charges a regiment of chargeEvenShare of its men or fewer, once it is within reach (item 19)",
			function()
				local tuned = withEvenShare(B)
				local state, ai = battle({
					line(1, 1, 0, 0, 0, { holdFire = true, strength = 15 }),
					line(2, 2, 0, 50, math.pi, { holdFire = true }),
				}, { 2 }, nil, tuned)
				local seen = false
				for _ = 1, 60 do
					run(state, 0.1)
					seen = seen or (Battle.regiment(state, 2) :: any).charge ~= nil
				end
				t.expect(seen).toBe(true)
				t.expect(ai ~= nil).toBe(true)
				-- 170 studs off, beyond reach: it marches up first, then charges from inside the reach.
				local near, ai2 = battle({
					line(1, 1, 0, 0, 0, { holdFire = true, strength = 15 }),
					line(2, 2, 0, 170, math.pi, { holdFire = true }),
				}, { 2 }, nil, tuned)
				local started: number? = nil
				for _ = 1, 250 do
					run(near, 0.1)
					local r = Battle.regiment(near, 2) :: any
					if started == nil and r.charge ~= nil then
						started = r.z
					end
				end
				t.expect(started ~= nil and started <= 120 + 1).toBe(true)
				t.expect(ai2 ~= nil).toBe(true)
				-- Far off (350 studs): no charge.
				local far, ai3 = battle({
					line(1, 1, 0, 0, 0, { holdFire = true, strength = 15 }),
					line(2, 2, 0, 350, math.pi, { holdFire = true }),
				}, { 2 }, nil, tuned)
				run(far, 3)
				t.expect(AIPlanner.actionOf(ai3[2], 2) ~= "Charge").toBe(true)
			end
		)

		t.it("Behind, leaves a weaker regiment in front of it to the muskets (docs/ai-decision-tree.md)", function()
			local state, ai = battle({
				line(1, 1, 0, 0, 0, { holdFire = true, strength = 18 }),
				line(2, 2, 0, 50, math.pi, { holdFire = true }),
			}, { 2 })
			ai[2].bands = { [2] = "Behind" }
			local seen = false
			for _ = 1, 60 do
				run(state, 0.1)
				seen = seen or (Battle.regiment(state, 2) :: any).charge ~= nil
			end
			t.expect(seen).toBe(false)
			t.expect(ai ~= nil).toBe(true)
		end)

		t.it("stays in a losing brawl to the last man (Dec 22)", function()
			local state, ai = battle({
				line(1, 1, 0, 0, 0, { holdFire = true }),
				line(2, 2, 0, 40, math.pi, { holdFire = true, strength = 40 }),
			}, { 2 })
			Battle.order(state, 1, { kind = "Charge", targetId = 2 })
			for _ = 1, 40 do
				run(state, 1)
				t.expect(AIPlanner.actionOf(ai[2], 2) ~= "Withdraw").toBe(true)
			end
		end)

		t.it("with ai.withdrawOnLosses on: stays in hand to hand unless clearly losing, not before 6 s", function()
			local on = Fixtures.balanceWith({ ai = { withdrawOnLosses = true } })
			local function charged(strength: number): (any, any)
				local state, ai = battle({
					line(1, 1, 0, 0, 0, { holdFire = true }),
					line(2, 2, 0, 40, math.pi, { holdFire = true, strength = strength }),
				}, { 2 }, nil, on)
				Battle.order(state, 1, { kind = "Charge", targetId = 2 })
				run(state, 3, function(st: any): boolean
					return st.inMelee[2] == true
				end)
				return state, ai
			end
			-- An even fight: still in it 20 s later.
			local even, ai1 = charged(80)
			run(even, 20)
			t.expect(even.inMelee[2] == true).toBe(true)
			t.expect(AIPlanner.actionOf(ai1[2], 2) ~= "Withdraw").toBe(true)
			-- Losing badly (40 men against 80): still fighting at 5 s, and by 14 s it has fallen back
			-- (or been cut down in the brawl, Dec 22); it doesn't charge back in.
			local losing, ai2 = charged(40)
			run(losing, 5)
			t.expect(losing.inMelee[2] == true).toBe(true)
			run(losing, 9)
			local lr = Battle.regiment(losing, 2) :: any
			local done = lr.strength == 0 or lr.moraleState == "Spent" or lr.moraleState == "Broken"
			t.expect(AIPlanner.actionOf(ai2[2], 2) == "Withdraw" or done).toBe(true)
			run(losing, 15)
			t.expect(AIPlanner.actionOf(ai2[2], 2) ~= "Charge").toBe(true)
		end)

		t.it("charges a shaken enemy's flank with cavalry, never a square", function()
			local state, ai = battle({
				line(1, 1, 0, 0, 0, { holdFire = true }),
				line(2, 2, 160, 0, -math.pi / 2, { role = "Cavalry", strength = 40 }), -- 60 studs off the line's end: reach and run-up go to the nearest man (item 19)
			}, { 2 })
			local target = Battle.regiment(state, 1) :: any
			target.morale = 40
			target.moraleState = "Shaken"
			target.holdFacing = true -- (turning to face the horse swings the line's end out of reach)
			run(state, 6)
			t.expect(AIPlanner.actionOf(ai[2], 2)).toBe("Charge")
			local logged = false
			for _, entry in ai[2].log :: { string } do
				logged = logged or string.find(entry, "r2 Charge 1", 1, true) ~= nil
			end
			t.expect(logged).toBe(true)
			run(state, 60) -- R7: the flank it rides round is twice as far out (a 200-stud line)
			t.expect(target.strength).toBeLessThan(80) -- it hit home

			local sq, ai2 = battle({
				line(1, 1, 0, 0, 0, { holdFire = true, formation = "Square" }),
				line(2, 2, 160, 0, -math.pi / 2, { role = "Cavalry", strength = 40 }), -- 60 studs off the line's end: reach and run-up go to the nearest man (item 19)
			}, { 2 })
			local t2 = Battle.regiment(sq, 1) :: any
			t2.morale = 40
			t2.moraleState = "Shaken"
			run(sq, 6)
			t.expect(AIPlanner.actionOf(ai2[2], 2) ~= "Charge").toBe(true)
		end)

		t.it("stands and fires at a full line in front of it rather than charge it (Jeremy Dec 22)", function()
			-- Two equal lines 80 studs apart: 90 s of volleys, and neither general orders a charge.
			local state, ai = battle(
				{ line(1, 1, 0, 0, 0, { strength = 40 }), line(2, 2, 0, 80, math.pi, { strength = 40 }) },
				{ 1, 2 }
			)
			local charged = false
			run(state, 90, function(s: any): boolean
				for _, r in s.regiments do
					charged = charged or r.charge ~= nil
				end
				local a, b = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
				return charged or a.strength <= 0.4 * b.strength or b.strength <= 0.4 * a.strength
			end)
			t.expect(charged).toBe(false)
			t.expect(ai[1] ~= nil).toBe(true)
		end)

		t.it(
			"rides out with its horse at steady foot and charges the flank (Dec 22: it used to stand and wait; engagedPrey since Dec 23)",
			function()
				withEngaged(function()
					local state, ai = battle({
						line(1, 1, 0, -110, 0, { strength = 40 }),
						line(2, 2, 0, 110, math.pi, { strength = 40, holdFire = true }),
						line(3, 1, -90, -120, 0, { role = "Cavalry", strength = 30 }),
					}, { 1 });
					(Battle.regiment(state, 2) :: any).holdFacing = true -- (it would turn to meet the horse before the order comes)
					local band = nil :: string?
					run(state, 90, function(s: any): boolean
						local horse, foot = Battle.regiment(s, 3) :: any, Battle.regiment(s, 2) :: any
						if horse.charge then
							band = Arcs.band(foot, horse.x, horse.z, B)
						end
						return horse.charge ~= nil
					end)
					t.expect(AIPlanner.actionOf(ai[1], 3)).toBe("Charge")
					t.expect(band).toBe("Flank")
				end)
			end
		)

		t.it(
			"stays in line while horse only stands off its flank (Dec 23: squares for horse that never came)",
			function()
				local state, ai = battle({
					line(1, 1, -140, 60, 0, { role = "Cavalry", strength = 30 }), -- 100 studs off the end, standing
					line(2, 2, 0, 60, math.pi, { strength = 40 }),
				}, { 2 })
				run(state, 10)
				t.expect(AIPlanner.actionOf(ai[2], 2) ~= "FormSquare").toBe(true)
				t.expect((Battle.regiment(state, 2) :: any).formation).toBe("Line")
			end
		)

		t.it("forms square when horse rides at its flank, and leaves it soon after the horse turns away", function()
			local state, ai = battle({
				line(1, 1, -300, 60, 0, { role = "Cavalry", strength = 30 }),
				line(2, 2, 0, 60, math.pi, { strength = 40 }),
			}, { 2 })
			Battle.order(state, 1, { kind = "Move", x = -60, z = 60 }) -- (at the walk)
			local formed = false
			run(state, 20, function(s: any): boolean
				formed = (Battle.regiment(s, 2) :: any).formingTo == "Square"
				return formed
			end)
			t.expect(formed).toBe(true)
			t.expect(Charge.gap(Battle.regiment(state, 1) :: any, Battle.regiment(state, 2) :: any) > 40).toBe(true)
			Battle.order(state, 1, { kind = "Move", x = -500, z = 60 })
			run(state, 20, function(_: any): boolean
				return AIPlanner.actionOf(ai[2], 2) == "LeaveSquare"
			end)
			t.expect(AIPlanner.actionOf(ai[2], 2)).toBe("LeaveSquare")
		end)

		t.it("opens up its square once no horse threatens it, even in a firefight (Dec 23)", function()
			local state, ai = battle({
				line(1, 1, 0, 0, 0, { strength = 40 }),
				line(2, 2, 0, 70, math.pi, { strength = 40, formation = "Square" }),
				line(3, 1, -60, 70, 0, { role = "Cavalry", strength = 30 }), -- right beside it
			}, { 2 })
			run(state, 5) -- (it stands and fires in square while the horse is there)
			t.expect((Battle.regiment(state, 2) :: any).formation).toBe("Square")
			local horse = Battle.regiment(state, 3) :: any
			horse.x, horse.z = -600, 0 -- gone
			run(state, 12, function(_: any): boolean
				return AIPlanner.actionOf(ai[2], 2) == "LeaveSquare"
			end)
			t.expect(AIPlanner.actionOf(ai[2], 2)).toBe("LeaveSquare")
		end)

		t.it(
			"cavalryThreat: charging it, riding at its flank, or on top of it; not standing off nor in front",
			function()
				local state = battle({
					line(1, 1, -140, 60, 0, { role = "Cavalry", strength = 30 }),
					line(2, 2, 0, 60, math.pi, { strength = 40 }),
					line(3, 1, 0, -100, 0, { role = "Cavalry", strength = 30 }),
				}, {})
				local horse, foot, ahead =
					Battle.regiment(state, 1) :: any, Battle.regiment(state, 2) :: any, Battle.regiment(state, 3) :: any
				t.expect(AIPolicy.cavalryThreat(foot, horse, B)).toBe(false) -- standing off the end
				horse.move = { x = 0, z = 60 }
				t.expect(AIPolicy.cavalryThreat(foot, horse, B)).toBe(true) -- riding at the flank
				horse.move = { x = -140, z = 400 }
				t.expect(AIPolicy.cavalryThreat(foot, horse, B)).toBe(false) -- riding past
				ahead.move = { x = 0, z = 60 }
				t.expect(AIPolicy.cavalryThreat(foot, ahead, B)).toBe(false) -- at its front, beyond charge reach
				ahead.z = -20
				t.expect(AIPolicy.cavalryThreat(foot, ahead, B)).toBe(true) -- at its front, within charge reach
				ahead.z = -100
				ahead.charging, ahead.chargeTargetId = true, 2
				t.expect(AIPolicy.cavalryThreat(foot, ahead, B)).toBe(true) -- charging it
				ahead.chargeTargetId = 99
				t.expect(AIPolicy.cavalryThreat(foot, ahead, B)).toBe(false) -- charging someone else
				horse.move, horse.x = nil, -45
				t.expect(AIPolicy.cavalryThreat(foot, horse, B)).toBe(true) -- right on top of it
			end
		)

		t.it("switches at most once per 3 s (but forms square at once), after a 0.5 to 1.5 s reaction delay", function()
			local state, ai = battle({
				line(1, 1, 0, 0, 0),
				line(2, 2, 0, 400, math.pi),
				line(3, 1, 200, 0, 0, { role = "Cavalry", strength = 40 }),
			}, { 1, 2 }, 9)
			run(state, 240)
			for side = 1, 2 do
				local last: { [string]: number } = {}
				for _, line_ in ai[side].log :: { string } do
					local time, id = string.match(line_, "^([%d%.]+) r(%d+) ")
					local now = tonumber(time) :: number
					if string.find(line_, " retarget ", 1, true) then
						continue -- a new target for the same action is not a switch
					end
					if string.find(line_, " FormSquare", 1, true) then
						last[id :: string] = nil -- horse riding in: square at once (Dec 23)
						continue
					end
					if last[id :: string] then
						t.expect(now - last[id :: string] >= 2.95).toBe(true)
					end
					last[id :: string] = now
				end
			end
		end)

		t.it("is deterministic: AI vs AI with the same seed gives the same battle", function()
			local function go(seed: number): string
				local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 400, math.pi) }, { 1, 2 }, seed)
				run(s, 120)
				return Battle.fingerprint(s)
			end
			t.expect(go(5)).toBe(go(5))
			t.expect(go(5) ~= go(6)).toBe(true)
		end)
	end)
end
