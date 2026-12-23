--!strict
--[[
	Lune test runner: `lune run tests/run` from the repo root.
	Finds every tests/*.spec.luau, runs it, prints a summary and exits 1 on any failure.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local TestKit = require("./lib/TestKit")

local TESTS_DIR = "tests"

local specFiles: { string } = {}
for _, name in fs.readDir(TESTS_DIR) do
	local only = process.args[1] -- lune run tests/run Steady: only the specs with this in their name
	if string.sub(name, -10) == ".spec.luau" and (only == nil or string.find(name, only, 1, true)) then
		table.insert(specFiles, name)
	end
end
table.sort(specFiles)

local kit, results = TestKit.new()
for _, file in specFiles do
	print(`{file}`)
	local moduleName = string.sub(file, 1, -6) -- strip ".luau"
	local ok, err = pcall(function()
		local spec = (require :: any)("./" .. moduleName)
		spec(kit)
	end)
	if not ok then
		results.failed += 1
		table.insert(results.failures, `{file} failed to load: {err}`)
		print(`  FAIL  {file} failed to load: {err}`)
	end
end

print(`\n{results.passed} passed, {results.failed} failed, {#specFiles} spec files`)
if results.failed > 0 then
	for _, failure in results.failures do
		print(`  - {failure}`)
	end
	process.exit(1)
end
