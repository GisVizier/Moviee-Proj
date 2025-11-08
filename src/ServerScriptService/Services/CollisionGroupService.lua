local CollisionGroupService = {}

-- Services
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local LogService = require(Locations.Modules.Systems.Core.LogService)

-- Constants
local PLAYER_COLLISION_GROUP = "Players"

function CollisionGroupService:Init()
	LogService:RegisterCategory("COLLISION", "Player collision group management")

	-- Register collision group for players if it doesn't exist
	local success, error = pcall(function()
		PhysicsService:RegisterCollisionGroup(PLAYER_COLLISION_GROUP)
	end)

	if success then
		LogService:Info("COLLISION", "Created player collision group")
	else
		-- Group might already exist, which is fine
		LogService:Debug("COLLISION", "Player collision group already exists or failed to create", { Error = error })
	end

	-- Set players to not collide with each other
	local setSuccess, setError = pcall(function()
		PhysicsService:CollisionGroupSetCollidable(PLAYER_COLLISION_GROUP, PLAYER_COLLISION_GROUP, false)
	end)

	if setSuccess then
		LogService:Info("COLLISION", "Players configured to not collide with each other")
	else
		LogService:Error("COLLISION", "Failed to configure player collision", { Error = setError })
	end

	LogService:Info("COLLISION", "CollisionGroupService initialized")
end

function CollisionGroupService:SetCharacterCollisionGroup(character)
	if not character or not character:IsA("Model") then
		LogService:Warn("COLLISION", "Invalid character provided to SetCharacterCollisionGroup")
		return false
	end

	local success = true
	local partsProcessed = 0

	-- Apply collision group to all BaseParts in the character
	for _, part in pairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			local partSuccess, partError = pcall(function()
				part.CollisionGroup = PLAYER_COLLISION_GROUP
			end)

			if partSuccess then
				partsProcessed = partsProcessed + 1
			else
				LogService:Warn("COLLISION", "Failed to set collision group for part", {
					Character = character.Name,
					Part = part.Name,
					Error = partError,
				})
				success = false
			end
		end
	end

	if success then
		LogService:Debug("COLLISION", "Character collision group set successfully", {
			Character = character.Name,
			PartsProcessed = partsProcessed,
		})
	end

	return success
end

function CollisionGroupService:RemoveCharacterFromCollisionGroup(character)
	if not character or not character:IsA("Model") then
		return
	end

	-- Reset all parts back to default collision group
	for _, part in pairs(character:GetDescendants()) do
		if part:IsA("BasePart") then
			pcall(function()
				part.CollisionGroup = "Default"
			end)
		end
	end

	LogService:Debug("COLLISION", "Character removed from collision group", { Character = character.Name })
end

return CollisionGroupService
