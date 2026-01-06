local ServiceLoader = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)

local LogService = nil
local TestMode = nil

local function getLogService()
	if not LogService then
		LogService = require(Locations.Modules.Systems.Core.LogService)
	end
	return LogService
end

local function getTestMode()
	if not TestMode then
		TestMode = require(ReplicatedStorage:WaitForChild("TestMode"))
	end
	return TestMode
end

function ServiceLoader:LoadModules(container, moduleNames, moduleType)
	local loaded = {}
	local log = getLogService()
	local testMode = getTestMode()
	local shouldLog = testMode.Logging.LogServiceInitialization

	for _, moduleName in pairs(moduleNames) do
		local success, module = pcall(function()
			return require(container:WaitForChild(moduleName))
		end)

		if success then
			loaded[moduleName] = module
			if shouldLog then
				log:Debug("SYSTEM", `{moduleType} loaded: {moduleName}`)
			end

			if module.Init then
				module:Init()
				if shouldLog then
					log:Debug("SYSTEM", `{moduleType} initialized: {moduleName}`)
				end
			end
		else
			log:Error("SYSTEM", `Failed to load {moduleType} {moduleName}`, { Error = module })
		end
	end

	return loaded
end

function ServiceLoader:GetServices()
	return game:GetService("Players"),
		game:GetService("RunService"),
		game:GetService("ReplicatedStorage"),
		game:GetService("ServerScriptService"),
		game:GetService("ServerStorage"),
		game:GetService("UserInputService"),
		game:GetService("TweenService")
end

function ServiceLoader:GetLocalPlayer()
	return game:GetService("Players").LocalPlayer
end

return ServiceLoader
