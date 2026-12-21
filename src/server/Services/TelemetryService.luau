--!strict
--[[
	TelemetryService
	AnalyticsService events and the error log.

	M0 stub. init() only wires references and never yields; start() may connect events and spawn loops.
]]

local TelemetryService = {}

function TelemetryService.init(_services: { [string]: any }) end

function TelemetryService.start() end

return TelemetryService
