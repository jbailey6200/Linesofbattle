--!strict
--[[
	BatteryView: a battery's guns, limbers and teams as drawn (Guns), and which of its men are at them.
	SoldierRenderer calls step before RegimentView.update; view.serving then says where the men with a place
	at a gun are, and RegimentView puts them there (the guards and anyone else are ordinary foot).
]]
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Battery = require(ReplicatedStorage.Shared.Sim.Battery)
local BatteryDrill = require(ReplicatedStorage.Shared.Sim.BatteryDrill)
local Formations = require(ReplicatedStorage.Shared.Sim.Formations)
local GunDrill = require(script.Parent.Anim.GunDrill)
local GunKit = require(ReplicatedStorage.Shared.Config.GunKit)
local GunState = require(script.Parent.GunState)
local Guns = require(script.Parent.Guns)

local BatteryView = {}

BatteryView.KIND = "british" -- until a player can pick his gun

export type Drawn = {
	id: number,
	kind: string,
	cloth: Color3?,
	facings: Color3?,
	guns: { Guns.Gun },
	muzzles: { CFrame },
	at: number, -- clock of the last step
}

function BatteryView.new(id: number, cloth: Color3?, facings: Color3?): Drawn
	Guns.warm(BatteryView.KIND)
	return { id = id, kind = BatteryView.KIND, cloth = cloth, facings = facings, guns = {}, muzzles = {}, at = 0 }
end

function BatteryView.destroy(b: Drawn)
	for _, g in b.guns do
		Guns.destroy(g)
	end
	table.clear(b.guns)
end

--[[
	Draws the battery with its front's middle at (x, z) and returns each serving man by slot: his root, and
	his joints or nil if he is in a saddle. mask: who lives. guns: how many it has (the snapshot's files).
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
	cframes: { CFrame }
): { [number]: Guns.Man }
	local now = os.clock()
	local dt = math.clamp(now - b.at, 0, 0.5)
	b.at = now
	local soldiers = #mask - Formations.BEARERS
	local rx, rz = math.cos(facing), -math.sin(facing)
	local serving: { [number]: Guns.Man } = {}
	for k, posts in Battery.posts(mask, soldiers, guns) do
		local along = Battery.gunX(k, guns)
		local rate = Battery.loadRate(Battery.crew(posts), BatteryDrill.MEN_PER_GUN)
		local state = GunState.of(b.id, k, along, rate, now)
		if state then
			local g = b.guns[k]
			if g == nil then
				g = Guns.new(b.kind, b.id, k, b.cloth, b.facings)
				b.guns[k] = g
			end
			local plan = GunDrill.plan(state, GunKit.guns[b.kind] :: any)
			local drawn = Guns.draw(g, plan, x + rx * along, z + rz * along, facing, canister, dt, parts, cframes)
			b.muzzles[k] = drawn.muzzle
			for place, man in drawn.men do
				local slot = posts[place]
				if slot then
					serving[slot] = man
				end
			end
		end
	end
	return serving
end

return BatteryView
