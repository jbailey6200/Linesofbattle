--!strict
-- Ordinal: "1st", "12th", "22nd": a regiment's number in words. The one place that makes them.

local Ordinal = {}

function Ordinal.of(n: number): string
	local tens, ones = n % 100, n % 10
	local suffix = if tens >= 11 and tens <= 13
		then "th"
		elseif ones == 1 then "st"
		elseif ones == 2 then "nd"
		elseif ones == 3 then "rd"
		else "th"
	return `{n}{suffix}`
end

return Ordinal
