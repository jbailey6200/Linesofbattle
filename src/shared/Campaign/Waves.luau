--!strict
--[[
	Waves: a campaign battle's attacks, for telling the player where the next one is coming. Regiments of
	the enemy with the same `release` second are one attack; its places are the nodes they march on.
	Pure (tests/Campaign.spec.luau). The server writes the one that has just set out in the Workspace
	attribute CampaignWave, "2|4|Stone bridge,Broad ford"; the client reads it.
]]

local Waves = {}

export type Wave = { at: number, places: { string } }

-- In order of time. names: node id -> its name.
function Waves.list(def: any, names: { [number]: string }): { Wave }
	local byTime: { [number]: Wave } = {}
	local out: { Wave } = {}
	for _, line in def.regiments do
		if line.side == 2 then
			local at = line.release or 0
			local wave = byTime[at]
			if wave == nil then
				wave = { at = at, places = {} }
				byTime[at] = wave
				table.insert(out, wave)
			end
			local name = names[line.goal]
			if name and table.find(wave.places, name) == nil then
				table.insert(wave.places, name)
			end
		end
	end
	table.sort(out, function(a: Wave, b: Wave): boolean
		return a.at < b.at
	end)
	return out
end

-- The last attack that has set out by `time` (0: none yet).
function Waves.index(waves: { Wave }, time: number): number
	local n = 0
	for i, wave in waves do
		if time >= wave.at then
			n = i
		end
	end
	return n
end

function Waves.write(waves: { Wave }, index: number): string?
	local wave = waves[index]
	return if wave then `{index}|{#waves}|{table.concat(wave.places, ",")}` else nil
end

-- Its number, how many there are, and its places in words ("Stone bridge and Broad ford").
function Waves.read(raw: any, joiner: string): (number?, number, string)
	if type(raw) ~= "string" then
		return nil, 0, ""
	end
	local i, n, places = string.match(raw, "^(%d+)|(%d+)|(.*)$")
	if i == nil then
		return nil, 0, ""
	end
	return tonumber(i), tonumber(n) or 0, (string.gsub(places :: string, ",", joiner))
end

return Waves
