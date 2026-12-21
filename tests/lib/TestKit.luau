--!strict
--[[
	TestKit: a tiny test framework for Lune specs.
	A spec module returns function(t: TestKit.Kit) and calls t.describe / t.it / t.expect inside it.
]]

export type Expectation = {
	toBe: (expected: any) -> (),
	toEqual: (expected: any) -> (),
	toBeNear: (expected: number, tolerance: number?) -> (),
	toBeTruthy: () -> (),
	toBeFalsy: () -> (),
	toBeGreaterThan: (n: number) -> (),
	toBeLessThan: (n: number) -> (),
	toThrow: () -> (),
}

export type Kit = {
	describe: (name: string, fn: () -> ()) -> (),
	it: (name: string, fn: () -> ()) -> (),
	expect: (value: any) -> Expectation,
}

export type Results = { passed: number, failed: number, failures: { string } }

local function show(v: any): string
	if type(v) == "string" then
		return string.format("%q", v)
	end
	return tostring(v)
end

local function deepEqual(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function fail(message: string)
	error(message, 3)
end

local function expect(value: any): Expectation
	return {
		toBe = function(expected: any)
			if value ~= expected then
				fail(`expected {show(expected)}, got {show(value)}`)
			end
		end,
		toEqual = function(expected: any)
			if not deepEqual(value, expected) then
				fail(`tables differ (got {show(value)})`)
			end
		end,
		toBeNear = function(expected: number, tolerance: number?)
			local tol = tolerance or 1e-9
			if type(value) ~= "number" or math.abs(value - expected) > tol then
				fail(`expected {expected} +/- {tol}, got {show(value)}`)
			end
		end,
		toBeTruthy = function()
			if not value then
				fail(`expected a truthy value, got {show(value)}`)
			end
		end,
		toBeFalsy = function()
			if value then
				fail(`expected a falsy value, got {show(value)}`)
			end
		end,
		toBeGreaterThan = function(n: number)
			if not (value > n) then
				fail(`expected > {n}, got {show(value)}`)
			end
		end,
		toBeLessThan = function(n: number)
			if not (value < n) then
				fail(`expected < {n}, got {show(value)}`)
			end
		end,
		toThrow = function()
			if pcall(value) then
				fail("expected the function to throw")
			end
		end,
	}
end

local TestKit = {}

function TestKit.new(): (Kit, Results)
	local results: Results = { passed = 0, failed = 0, failures = {} }
	local stack: { string } = {}

	local kit: Kit = {
		describe = function(name: string, fn: () -> ())
			table.insert(stack, name)
			fn()
			table.remove(stack)
		end,
		it = function(name: string, fn: () -> ())
			local fullName = table.concat(stack, " > ") .. " > " .. name
			local ok, err = pcall(fn)
			if ok then
				results.passed += 1
				print(`  ok    {fullName}`)
			else
				results.failed += 1
				table.insert(results.failures, `{fullName}: {err}`)
				print(`  FAIL  {fullName}\n        {err}`)
			end
		end,
		expect = expect,
	}
	return kit, results
end

return TestKit
