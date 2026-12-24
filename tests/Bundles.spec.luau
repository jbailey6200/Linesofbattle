--!strict
-- Bundles and the Robux grant (Config/Economy BUNDLES, Lobby/Shop).
local Catalog = require("../src/shared/Config/Catalog")
local Economy = require("../src/shared/Config/Economy")
local Profile = require("../src/shared/Lobby/Profile")
local Shop = require("../src/shared/Lobby/Shop")
local TestKit = require("./lib/TestKit")

local function player(gold: number, owned: { string }?): any
	local d: any = Profile.default(0)
	d.gold = gold
	for _, id in owned or {} do
		d.owned[id] = true
	end
	return d
end

return function(t: TestKit.Kit)
	t.describe("Bundles", function()
		t.it(
			"hold real items that are sold, once each, about a quarter under their sum, with no product yet",
			function()
				local ids: { [string]: boolean } = {}
				for _, b in Economy.BUNDLES do
					t.expect(ids[b.id]).toBe(nil)
					ids[b.id] = true
					t.expect(Catalog.get(b.id)).toBe(nil) -- a bundle id is never an item id
					t.expect(b.productId).toBe(0)
					local seen: { [string]: boolean } = {}
					for _, id in b.items do
						local item = Catalog.get(id)
						t.expect(item ~= nil and item.shop and item.kind ~= "unit").toBe(true)
						t.expect(seen[id]).toBe(nil)
						seen[id] = true
					end
					local off = 1 - b.price / Shop.bundleSum(b)
					t.expect(off > 0.22 and off < 0.28).toBe(true)
				end
			end
		)
		t.it("a new player's starter gold buys the starter pack, or one hat", function()
			local d = player(Economy.STARTER_GOLD)
			t.expect((Shop.bundlePrice(d, "bundle_starter"))).toBe(4000)
			t.expect((Shop.check(d, "hat_round"))).toBe(4000)
			t.expect((Shop.buy(d, "bundle_starter"))).toBe(true)
			t.expect(d.gold).toBe(0)
			t.expect(d.owned.hat_tricorne and d.owned.dye_14).toBe(true)
			t.expect(select(2, Shop.buy(d, "bundle_starter"))).toBe("owned") -- once only
		end)
		t.it("owning part of it lowers the price by that part's share", function()
			local d = player(20000, { "coat_closed_double" })
			local price, why, missing = Shop.bundlePrice(d, "bundle_grenadier")
			t.expect(price).toBe(6750) -- 9,750 x 9,000 / 13,000
			t.expect(why).toBe(nil)
			t.expect(#missing).toBe(3)
			local ok, _, paid = Shop.buy(d, "bundle_grenadier")
			t.expect(ok).toBe(true)
			t.expect(paid).toBe(6750)
			t.expect(d.gold).toBe(20000 - 6750)
			t.expect(d.owned.emb_grenade).toBe(true)
		end)
		t.it("never costs more than the pieces he still lacks", function()
			for _, b in Economy.BUNDLES do
				for i in b.items do
					local d = player(0, b.items)
					d.owned[b.items[i]] = nil
					local price = Shop.bundlePrice(d, b.id) :: number
					local item = Catalog.get(b.items[i]) :: any
					t.expect(price > 0 and price <= item.price).toBe(true)
				end
			end
		end)
		t.it("shows the price when the gold is short, and takes nothing", function()
			local d = player(100)
			local price, why = Shop.bundlePrice(d, "bundle_dyes")
			t.expect(price).toBe(6750)
			t.expect(why).toBe("gold")
			t.expect(select(2, Shop.check(d, "bundle_dyes"))).toBe("gold")
			t.expect((Shop.buy(d, "bundle_dyes"))).toBe(false)
			t.expect(d.gold).toBe(100)
			t.expect(next(d.owned)).toBe(nil)
			t.expect(select(2, Shop.bundlePrice(d, "bundle_nope"))).toBe("unknown")
			t.expect(select(2, Shop.bundlePrice(d, 5))).toBe("unknown")
		end)
	end)

	t.describe("Bought with Robux", function()
		t.it("an item is given; bought again, it gives its gold price instead of nothing", function()
			local d = player(0)
			t.expect(Shop.grantPaid(d, "unit_light")).toBe(0)
			t.expect(d.owned.unit_light).toBe(true)
			t.expect(Shop.grantPaid(d, "unit_light")).toBe(Economy.PRICES.unit_light)
			t.expect(Shop.grantPaid(d, "nope")).toBe(nil)
			t.expect(Shop.grantPaid(d, "dye_1")).toBe(nil) -- free: never sold
		end)
		t.it("a bundle gives every missing item, and gold for the share already owned", function()
			local d = player(0, { "coat_closed_double" })
			t.expect(Shop.grantPaid(d, "bundle_grenadier")).toBe(3000)
			t.expect(d.owned.hat_grenadier and d.owned.kit_sash and d.owned.emb_grenade).toBe(true)
			t.expect(Shop.grantPaid(d, "bundle_grenadier")).toBe(9750)
		end)
	end)
end
