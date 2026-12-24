--!strict
--[[
	TimeWords: times as words, tested in Lune. clock: "1:05". span: a longer wait in its two biggest
	parts (when the weekly board starts again): "2 days 4 hours", "3 hours", "12 minutes".
]]

local TimeWords = {}

local DAY = 86400

function TimeWords.clock(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function count(n: number, one: string, many: string): string
	return if n == 1 then `1 {one}` else `{n} {many}`
end

-- s: Strings.Time.
function TimeWords.span(left: number, s: any): string
	local days, hours = left // DAY, (left % DAY) // 3600
	if days > 0 then
		local words = count(days, s.Day, s.Days)
		return if hours > 0 then `{words} {count(hours, s.Hour, s.Hours)}` else words
	elseif hours > 0 then
		return count(hours, s.Hour, s.Hours)
	end
	return count(math.max(1, left // 60), s.Minute, s.Minutes)
end

return TimeWords
