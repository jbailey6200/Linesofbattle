--!strict
--[[
	BatteryView: a battery's guns, limbers and teams as drawn (Guns), and which of its men are at them.
	SoldierRenderer calls step before RegimentView.update; view.serving then says where the men with a place
	at a gun are, and RegimentView puts them there (the guards and anyone else are ordinary foot).
	Hand to hand (Jeremy Dec 24) its riders take the near wheeler and the near leader out of the team, ride
	them where the brawl has them, and bring them back. If it breaks, the guns stay and the team goes.
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Battery = require(ReplicatedStorage.Shared.Sim.Battery)
local BatteryDrill = require(ReplicatedStorage.Shared.Sim.BatteryDrill)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local GunDrill = require(script.Parent.Anim.GunDrill)
local GunKit = require(ReplicatedStorage.Shared.Config.GunKit)
local GunNames = require(ReplicatedStorage.Shared.Config.GunNames)
local GunStats = require(ReplicatedStorage.Shared.Config.GunStats)
local GunState = require(script.Parent.GunState)
local Guns = require(script.Parent.Guns)

local BatteryView = {}

BatteryView.KIND = "british" -- unless the roster says which (arms.gun, the testing ground)
BatteryView.HORSES = { [6] = 1, [7] = 3 } -- the horse of the team each rider takes
BatteryView.REACH = 4 -- studs: a man this near his place has his tool in hand
BatteryView.WALK = 2.5 -- studs/s: men carrying a mortar this fast are drawn at the full step
BatteryView.HOME = 4 -- studs: a rider this near his place gets off, or is back in the team

export type Drawn = {
	id: number,
	kind: string,
	cloth: Color3?,
	facings: Color3?,
	guns: { Guns.Gun },
	muzzles: { CFrame },
	at: number, -- clock of the last step
	living: number, -- men, then
	riding: { [number]: { [number]: number } }, -- per gun, by slot, the horse he has out of the team
	homes: { [number]: Vector3 }, -- by slot, where his place at the gun is
	walked: { [number]: number }, -- per gun, studs it has been carried
	spots: { [number]: Vector3 }, -- per gun, where it was at the last step
	march: number, -- 0 standing to 1 at a walk
}

function BatteryView.kindOf(gun: string?): string
	return GunNames.of(gun) or BatteryView.KIND
end

function BatteryView.new(id: number, cloth: Color3?, facings: Color3?, gun: string?): Drawn
	local kind = BatteryView.kindOf(gun)
	Guns.warm(kind)
	return {
		id = id,
		kind = kind,
		cloth = cloth,
		facings = facings,
		guns = {},
		muzzles = {},
		at = 0,
		living = 0,
		riding = {},
		homes = {},
		walked = {},
		spots = {},
		march = 0,
	}
end

BatteryView.mortar = GunNames.isMortar

function BatteryView.destroy(b: Drawn)
	for _, g in b.guns do
		Guns.destroy(g)
	end
	table.clear(b.guns)
end

--[[
	Draws the battery with its front's middle at (x, z) and returns each serving man by slot: his root, and
	his joints or nil if he is in a saddle. mask: who lives. guns: how many it has (the snapshot's files).
	loco: where each man is; brawl: the fighters while it is hand to hand; broken: it runs.
]]
function BatteryView.step(
	b: Drawn,
	x: number,
	z: number,
	facing: number,
	mask: { boolean },
	guns: number,
	canister: boolean,
	parts: { BasePart },
	cframes: { CFrame },
	loco: { [number]: { x: number, z: number, yaw: number } },
	brawl: { [number]: any }?,
	broken: boolean
): { [number]: Guns.Man }
	local now = os.clock()
	local dt = math.clamp(now - b.at, 0, 0.5)
	b.at = now
	local soldiers = #mask - Formations.BEARERS
	local living = 0
	for slot = 1, soldiers do
		living += if mask[slot] then 1 else 0
	end
	if living > b.living then
		for _, g in b.guns do
			Guns.remount(g)
		end
	end
	b.living = living
	local rx, rz = math.cos(facing), -math.sin(facing)
	local serving: { [number]: Guns.Man } = {}
	for k, posts in Battery.posts(mask, soldiers, guns) do
		local along = Battery.gunX(k, guns)
		local rate = Battery.loadRate(Battery.crew(posts), BatteryDrill.MEN_PER_GUN)
		local state = GunState.of(b.id, k, along, rate, now, GunStats.seconds(b.kind))
		if state then
			local g = b.guns[k]
			if g == nil then
				g = Guns.new(b.kind, b.id, k, b.cloth, b.facings)
				b.guns[k] = g
			end
			if GunNames.isCarried(b.kind) then
				local spot = Vector3.new(x + rx * along, 0, z + rz * along)
				local gone = (spot - (b.spots[k] or spot)).Magnitude
				b.spots[k] = spot
				if gone > 8 then
					gone = 0 -- (put somewhere else)
				end
				b.walked[k] = (b.walked[k] or k * 1.3) + gone -- (the two crews not in step)
				if k == 1 and dt > 0 then
					local want = math.clamp(gone / dt / BatteryView.WALK, 0, 1)
					b.march += (want - b.march) * math.min(1, dt * 6)
				end
				state.walked, state.march = b.walked[k], b.march
			end
			local plan = GunDrill.plan(state, GunKit.guns[b.kind] :: any)
			local riding = b.riding[k] or {}
			b.riding[k] = riding
			local teamed = #g.horses > 0
			for place, own in BatteryView.HORSES do
				local horse = Guns.mount(g, own)
				local slot = posts[place]
				if teamed and brawl and slot and brawl[slot] then
					local taken = false -- (another man has it since the places changed)
					for other, h in riding do
						taken = taken or (h == horse and other ~= slot)
					end
					if not taken then
						riding[slot] = horse
					end
				end
			end
			local gone: { [number]: boolean } = {}
			for place = 1, 9 do
				local slot = posts[place]
				local st, home = if slot then loco[slot] else nil, if slot then b.homes[slot] else nil
				gone[place] = slot == nil
					or not mask[slot]
					or (brawl ~= nil and brawl[slot] ~= nil)
					or (st ~= nil and home ~= nil and (st.x - home.X) ^ 2 + (st.z - home.Z) ^ 2 > BatteryView.REACH ^ 2)
			end
			local loose: Guns.Loose = { ridden = {}, left = broken, gone = gone, down = brawl ~= nil }
			for slot, horse in riding do
				local st, home = loco[slot], b.homes[slot]
				local back = not (brawl and brawl[slot])
					and (st == nil or home == nil or (st.x - home.X) ^ 2 + (st.z - home.Z) ^ 2 < BatteryView.HOME ^ 2)
				if not mask[slot] or st == nil or back then
					(riding :: any)[slot] = nil
				else
					loose.ridden[horse] = { x = st.x, z = st.z, yaw = st.yaw }
				end
			end
			local drawn =
				Guns.draw(g, plan, x + rx * along, z + rz * along, facing, canister, dt, parts, cframes, loose)
			b.muzzles[k] = drawn.muzzle
			for place, man in drawn.men do
				local slot = posts[place]
				if slot then
					serving[slot] = man
					b.homes[slot] = man.root.Position
				end
			end
			for place = BatteryDrill.FIRST_GUARD, BatteryDrill.MEN_PER_GUN do
				local slot = posts[place]
				local gx, gz = GunDrill.guard(state, place)
				if slot and gx and gz and teamed and drawn.men[place] == nil then
					local out = along - gx -- (BatteryDrill.place)
					serving[slot] = {
						root = CFrame.new(
							x + rx * out - math.sin(facing) * gz,
							0,
							z + rz * out - math.cos(facing) * gz
						),
						wait = true,
					}
				end
			end
			for slot, horse in riding do
				local saddle = drawn.saddles[horse]
				if saddle then
					local man: Guns.Man = serving[slot] or ({ root = saddle } :: Guns.Man)
					man.ride = saddle
					serving[slot] = man
				end
			end
		end
	end
	return serving
end

return BatteryView
