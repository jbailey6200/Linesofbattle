--!strict
local Banner = require("../src/client/UI/Banner")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")

local function input(extra: { [string]: any }): Banner.Input
	local i: { [string]: any } = {
		state = "Battle",
		secondsLeft = 0,
		ownSide = 1,
		winner = nil,
		reason = nil,
		losses = { 0, 0 },
		lasted = nil,
		ready = false,
	}
	for k, v in extra do
		i[k] = v
	end
	return i :: any
end

return function(t: TestKit.Kit)
	t.describe("Match banner (10.1)", function()
		t.it("counts down Deploy with a Ready button, then shows the battle clock", function()
			local d = Banner.view(input({ state = "Deploy", secondsLeft = 24.2 }), Strings)
			t.expect(d.title).toBe("Battle starts in 0:25")
			t.expect(d.showReady).toBe(true)
			t.expect(d.readyText).toBe(Strings.Match.Ready)
			t.expect(Banner.view(input({ state = "Deploy", ready = true }), Strings).readyText)
				.toBe(Strings.Match.ReadyWaiting)
			-- Alone, Deploy waits for Ready: no clock (Dec 22).
			local solo = Banner.view(input({ state = "Deploy", secondsLeft = 3590 }), Strings)
			t.expect(solo.title).toBe(Strings.Match.DeployWaiting)
			t.expect(solo.showReady).toBe(true)
			local b = Banner.view(input({ state = "Battle", secondsLeft = 612 }), Strings)
			t.expect(b.title).toBe("10:12")
			t.expect(b.showReady).toBe(false)
		end)

		t.it("shows Victory, Defeat or Draw from my side, with why and the losses", function()
			local win = Banner.view(
				input({
					state = "Results",
					winner = 1,
					reason = "routed",
					losses = { 21, 64 },
					lasted = 433,
					secondsLeft = 15,
				}),
				Strings
			)
			t.expect(win.title).toBe(Strings.Match.Victory)
			t.expect(win.lines[1]).toBe("The enemy broke and ran")
			t.expect(win.lines[2]).toBe("Losses: 21 of yours, 64 of theirs")
			t.expect(win.lines[3]).toBe("The battle lasted 7:13")
			t.expect(win.lines[4]).toBe("Next battle in 0:15")
			local loss = Banner.view(
				input({ state = "Results", winner = 1, ownSide = 2, reason = "tickets", losses = { 5, 9 } }),
				Strings
			)
			t.expect(loss.title).toBe(Strings.Match.Defeat)
			t.expect(loss.lines[1]).toBe("Your side lost too many soldiers")
			t.expect(loss.lines[2]).toBe("Losses: 9 of yours, 5 of theirs")
			t.expect(Banner.view(input({ state = "Results", winner = 0, reason = "time" }), Strings).title)
				.toBe(Strings.Match.Draw)
			local points = Banner.view(input({ state = "Results", winner = 2, reason = "points" }), Strings)
			t.expect(points.lines[1]).toBe("The enemy won on points")
		end)
	end)
end
