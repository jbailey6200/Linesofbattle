--!strict
--[[
	ShopModel: what the shop's cards and buttons say and do, as plain data tested in Lune (ShopPanel
	draws it). The rule of what can be bought is Lobby/Shop's; this only words it.
	- button: a gold button. Two taps buy; without the gold two taps lead to the Gold tab, if there is one.
	- set: a bundle's pieces, how many are owned, its price for this player.
	- robux: a Robux button from the price lookup: loading, a price, or a failed lookup that can be
	  tried again. None without a product id, for a tester, or while the save hasn't loaded.
	- layout: the card grid and tabs in LobbyPanels' design pixels (720 x 420). Buttons and tabs are 52
	  tall there: 44 px on the smallest phone.
]]

local ShopModel = {}

export type Who = {
	gold: number,
	tester: boolean,
	readOnly: boolean, -- or still loading: nothing can be bought
	goldTab: boolean, -- there is a Gold tab to go to
}
export type Button = {
	text: string,
	red: boolean,
	coin: boolean,
	dim: boolean,
	act: "none" | "arm" | "buy" | "short" | "gold", -- what a tap does
}

ShopModel.TABS = { "packs", "units", "sets", "dyes", "coats", "hats", "kit", "flag", "gold" }

ShopModel.LAYOUT = table.freeze({
	tabs = { x = 22, y = 64, w = 676, h = 52 },
	body = { x = 22, y = 122, w = 676, h = 262 },
	status = { x = 22, y = 386, w = 676, h = 28 },
	card = { w = 160, h = 222 }, -- four in a row
	set = { w = 326, h = 222 }, -- two in a row
	button = { y = 162, h = 52 },
	odds = { w = 58 }, -- the Odds button of a pack's card, its price beside it
})

export type Cell = { w: number, h: number, picture: number, name: number, small: number, button: number }

-- A card of a tab with n things: three or fewer share the whole width and height, so their pictures are
-- large and the tab isn't half empty.
function ShopModel.cell(n: number): Cell
	local l = ShopModel.LAYOUT
	if n > 3 then
		return { w = l.card.w, h = l.card.h, picture = 106, name = 116, small = 139, button = l.button.y }
	end
	local across = math.max(n, 2)
	return {
		w = math.floor((l.body.w - 8 - (across - 1) * 11) / across),
		h = 258,
		picture = 142,
		name = 152,
		small = 175,
		button = 198,
	}
end

function ShopModel.comma(n: number): string
	local out = tostring(math.floor(n))
	local k
	repeat
		out, k = string.gsub(out, "^(-?%d+)(%d%d%d)", "%1,%2")
	until k == 0
	return out
end

-- Gold for sale and allowed to be seen: a pack with a product, not a tester, a loaded save.
function ShopModel.goldTab(packs: { any }, tester: boolean, readOnly: boolean): boolean
	if tester or readOnly then
		return false
	end
	for _, p in packs do
		if p.productId > 0 then
			return true
		end
	end
	return false
end

function ShopModel.tabs(goldTab: boolean, sets: boolean): { string }
	local out = {}
	for _, t in ShopModel.TABS do
		if (t ~= "gold" or goldTab) and (t ~= "sets" or sets) then
			table.insert(out, t)
		end
	end
	return out
end

-- price: for this player. why: Lobby/Shop's reason. armed: its first tap was the last tap.
function ShopModel.button(price: number, why: string?, armed: boolean, who: Who, strings: any): Button
	local s = strings.Shop
	local function plain(text: string): Button
		return { text = text, red = false, coin = false, dim = false, act = "none" }
	end
	if who.tester then
		return plain(s.Free)
	elseif why == "owned" then
		return plain(s.Owned)
	elseif why == "open" then
		return plain(s.OpenToAll)
	end
	local n = ShopModel.comma(price)
	if why == "gold" then
		if armed and who.goldTab then
			return { text = s.GetGold, red = true, coin = false, dim = false, act = "gold" }
		end
		return { text = strings.format(s.Price, { n = n }), red = false, coin = true, dim = true, act = "short" }
	end
	if armed then
		return { text = strings.format(s.SureBuy, { n = n }), red = true, coin = true, dim = false, act = "buy" }
	end
	return { text = strings.format(s.Price, { n = n }), red = false, coin = true, dim = false, act = "arm" }
end

-- The status line after a tap that couldn't buy.
function ShopModel.short(price: number, who: Who, strings: any): string
	local s = strings.Shop
	return strings.format(
		if who.goldTab then s.ShortLink else s.Short,
		{ n = ShopModel.comma(math.max(1, price - who.gold)) }
	)
end

export type Piece = { id: string, name: string, owned: boolean }

function ShopModel.set(
	bundle: any,
	owns: (string) -> boolean,
	nameOf: (string) -> string,
	strings: any
): ({ Piece }, string)
	local s = strings.Shop
	local pieces: { Piece } = {}
	local have = 0
	for _, id in bundle.items do
		local mine = owns(id)
		have += if mine then 1 else 0
		table.insert(pieces, { id = id, name = nameOf(id), owned = mine })
	end
	local words = if have >= #pieces then s.SetAll else strings.format(s.SetOwned, { n = have, total = #pieces })
	return pieces, words
end

-- "3 free battles" on a unit he doesn't own; nil when there are none (or he has it).
function ShopModel.trial(trials: any, unitItem: string, owned: boolean, strings: any): string?
	local n = if type(trials) == "table" then trials[unitItem] else nil
	if owned or type(n) ~= "number" or n < 1 then
		return nil
	end
	return if n == 1 then strings.Shop.TrialsOne else strings.format(strings.Shop.Trials, { n = math.floor(n) })
end

export type Robux = { text: string, act: "none" | "prompt" | "retry" }

-- price: a number, "loading" or "failed" (UI/Lobby/RobuxPrices).
function ShopModel.robux(productId: number, price: any, who: Who, strings: any): Robux?
	if productId <= 0 or who.tester or who.readOnly then
		return nil
	end
	local s = strings.Shop
	if type(price) == "number" then
		return { text = strings.format(s.Robux, { n = ShopModel.comma(price) }), act = "prompt" }
	elseif price == "failed" then
		return { text = s.PriceFailed, act = "retry" }
	end
	return { text = s.PriceLoading, act = "none" }
end

-- Seconds until a product may be offered again after he closed its prompt, 0 for now.
function ShopModel.cooldown(declinedAt: number?, now: number, wait: number): number
	return if declinedAt then math.max(0, math.ceil(declinedAt + wait - now)) else 0
end

return ShopModel
