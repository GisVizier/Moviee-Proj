local CharacterService = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local RemoteEvents = require(Locations.Modules.RemoteEvents)
local CharacterLocations = require(Locations.Modules.Systems.Character.CharacterLocations)
local CrouchUtils = require(Locations.Modules.Systems.Character.CrouchUtils)
local HealthSystem = require(Locations.Modules.Systems.Character.HealthSystem)
local Config = require(Locations.Modules.Config)
local Log = require(Locations.Modules.Systems.Core.LogService)
local ServiceRegistry = require(Locations.Modules.Utils.ServiceRegistry)
local PartUtils = require(Locations.Modules.Utils.PartUtils)

-- Cache frequently accessed objects
local characterTemplate = nil
local garbageCollector = nil

-- State
CharacterService.ActiveCharacters = {}
CharacterService.IsSpawningCharacter = {} -- Track if a character is currently being spawned for a player
CharacterService.IsClientSetupComplete = {} -- Track if client has completed character setup

function CharacterService:Init()
	Log:RegisterCategory("CHARACTER", "Player character spawning and management")

	-- Initialize HealthSystem
	HealthSystem:Init()

	-- Cache character template for performance
	characterTemplate = ServerStorage.Models:WaitForChild("Character")
	-- Get garbage collector service safely
	if _G.Services and _G.Services.GarbageCollectorService then
		garbageCollector = _G.Services.GarbageCollectorService
	end

	RemoteEvents:ConnectServer("RequestCharacterSpawn", function(player)
		Log:Debug("CHARACTER", "Spawn request received", { Player = player.Name })
		self:SpawnCharacter(player)
	end)

	RemoteEvents:ConnectServer("RequestRespawn", function(player)
		-- Prevent respawn spam by checking if a spawn is already in progress
		if self.IsSpawningCharacter[player.UserId] then
			Log:Warn("CHARACTER", "Respawn request rejected - spawn already in progress", {
				Player = player.Name,
			})
			return
		end

		-- Prevent respawn if client hasn't completed setup of current character
		if not self.IsClientSetupComplete[player.UserId] then
			Log:Warn("CHARACTER", "Respawn request rejected - client setup not complete", {
				Player = player.Name,
			})
			return
		end

		Log:Debug("CHARACTER", "Respawn request received", { Player = player.Name })
		self:SpawnCharacter(player)
	end)

	RemoteEvents:ConnectServer("CharacterSetupComplete", function(player)
		self.IsClientSetupComplete[player.UserId] = true
		Log:Debug("CHARACTER", "Client setup complete", { Player = player.Name })
	end)

	-- TEMPORARY: Handle crouch state replication for visual sync (remove when real player rigs added)
	RemoteEvents:ConnectServer("CrouchStateChanged", function(player, isCrouching)
		local character = self:GetCharacter(player)
		if not character then
			return
		end

		-- Update server-side crouch state tracking
		if CrouchUtils.CharacterCrouchState[character] then
			CrouchUtils.CharacterCrouchState[character].IsCrouched = isCrouching
		else
			-- Initialize crouch state if it doesn't exist
			CrouchUtils.CharacterCrouchState[character] = {
				IsCrouched = isCrouching,
			}
		end

		-- Fire to all OTHER clients (excluding the sender) so they can see the crouch state
		-- The sender already has their own client-side visuals applied immediately
		local Players = game:GetService("Players")
		for _, otherPlayer in ipairs(Players:GetPlayers()) do
			if otherPlayer ~= player then
				RemoteEvents:FireClient("CrouchStateChanged", otherPlayer, player, isCrouching)
			end
		end
	end)

	Log:Debug("CHARACTER", "CharacterService initialized")
end

function CharacterService:SpawnCharacter(player)
	if not characterTemplate then
		Log:Error("CHARACTER", "Character template not found", { Player = player.Name })
		return nil
	end

	-- Mark that we're spawning a character for this player
	self.IsSpawningCharacter[player.UserId] = true

	-- Reset client setup completion flag (new spawn means new setup required)
	self.IsClientSetupComplete[player.UserId] = false

	-- Only remove existing character if it exists and is valid
	local existingCharacter = self.ActiveCharacters[player]
	if existingCharacter and existingCharacter.Parent then
		Log:Debug("CHARACTER", "Removing existing character before spawn", { Player = player.Name })
		self:RemoveCharacter(player)

		-- Wait a frame to ensure cleanup completes before spawning
		task.wait()
	end

	-- Create server-side character (Humanoid parts ONLY for voice chat)
	local characterModel = Instance.new("Model")
	characterModel.Name = player.Name

	-- Clone Humanoid parts from template (Humanoid, HumanoidRootPart, Head)
	local templateHumanoid = characterTemplate:FindFirstChildOfClass("Humanoid")
	local templateHumanoidRootPart = characterTemplate:FindFirstChild("HumanoidRootPart")
	local templateHead = characterTemplate:FindFirstChild("Head")

	if not templateHumanoid or not templateHumanoidRootPart or not templateHead then
		Log:Error("CHARACTER", "Humanoid parts not found in template", { Player = player.Name })
		return nil
	end

	-- Clone parts directly into character model
	local humanoid = templateHumanoid:Clone()
	local humanoidRootPart = templateHumanoidRootPart:Clone()
	local head = templateHead:Clone()

	humanoid.Parent = characterModel
	humanoidRootPart.Parent = characterModel
	head.Parent = characterModel

	-- ANCHOR all Humanoid parts (server has no physics, only position updates from client)
	humanoidRootPart.Anchored = true
	humanoidRootPart.CanCollide = false
	head.Anchored = true
	head.CanCollide = false

	-- Set PrimaryPart to HumanoidRootPart
	characterModel.PrimaryPart = humanoidRootPart

	characterModel.Parent = workspace

	-- CRITICAL FOR ROBLOX RECOGNITION (voice chat)
	player.Character = characterModel

	Log:Debug("CHARACTER", "Spawned minimal Humanoid model (server)", { Player = player.Name })

	-- Get spawn position from round system or default to lobby
	local spawnPosition = self:GetSpawnPosition()

	-- Position Humanoid model at spawn (simple CFrame - parts are anchored)
	humanoidRootPart.CFrame = CFrame.new(spawnPosition)

	-- Position Head using the template's original offset (preserves relative position from template)
	local originalOffset = templateHumanoidRootPart.CFrame:ToObjectSpace(templateHead.CFrame)
	head.CFrame = humanoidRootPart.CFrame * originalOffset

	self.ActiveCharacters[player] = characterModel

	-- Setup garbage collection tracking
	if garbageCollector then
		local trackingId = garbageCollector:TrackObject(characterModel, "Player_" .. player.Name, function()
			self:CleanupPlayerData(player)
		end)
		characterModel:SetAttribute("GCTrackingId", trackingId)
	end

	-- Register player with ServerReplicator for custom replication
	local serverReplicator = ServiceRegistry:GetService("ServerReplicator")
	if serverReplicator then
		serverReplicator:RegisterPlayer(player)
	end

	-- Setup Humanoid for VC and bubble chat
	self:SetupHumanoid(characterModel)

	-- Setup health tracking for player
	HealthSystem:SetupPlayer(player, 150) -- 150 max health as requested

	-- NOTE: Death detection is handled CLIENT-SIDE (client has the physics-enabled Root part)
	-- Server's HumanoidRootPart is anchored and doesn't move, so checking Y position here won't work

	-- Fire event to ALL clients to setup visual parts (so everyone can see this character)
	RemoteEvents:FireAllClients("CharacterSpawned", characterModel)

	-- Mark spawn as complete
	self.IsSpawningCharacter[player.UserId] = false

	Log:Info("CHARACTER", "Character spawned", { Player = player.Name, Position = characterModel.PrimaryPart.Position })
	return characterModel
end

function CharacterService:RemoveCharacter(player)
	local character = self.ActiveCharacters[player]

	if character then
		Log:Info("CHARACTER", "Removing character", { Player = player.Name })

		-- Fire to ALL clients so they can cleanup visual parts for this character
		-- CRITICAL: Fire BEFORE destroying so clients can properly cleanup references
		RemoteEvents:FireAllClients("CharacterRemoving", character)

		-- Wait briefly for clients to process the removal event
		task.wait(0.1)

		-- Unregister from ServerReplicator
		local serverReplicator = ServiceRegistry:GetService("ServerReplicator")
		if serverReplicator then
			serverReplicator:UnregisterPlayer(player)
		end

		-- Remove from collision group
		local collisionGroupService = ServiceRegistry:GetService("CollisionGroupService")
		if collisionGroupService then
			collisionGroupService:RemoveCharacterFromCollisionGroup(character)
		end

		-- Clear player.Character BEFORE destroying (prevents Roblox errors)
		if player.Character == character then
			player.Character = nil
		end

		-- NOTE: Client handles visual part cleanup automatically when character is destroyed

		-- Use garbage collector if available for safer cleanup
		if garbageCollector then
			garbageCollector:SafeDestroy(character, function()
				self:CleanupPlayerData(player)
			end)
		else
			character:Destroy()
			self:CleanupPlayerData(player)
		end

		Log:Debug("CHARACTER", "Character removed successfully", { Player = player.Name })
	end
end

function CharacterService:CleanupPlayerData(player)
	local character = self.ActiveCharacters[player]
	if not character then
		return
	end

	-- Clean up garbage collection tracking
	if garbageCollector then
		local trackingId = character:GetAttribute("GCTrackingId")
		if trackingId then
			garbageCollector:UntrackObject(trackingId)
		end
	end

	-- Clean up health tracking
	HealthSystem:CleanupPlayer(player)

	self.ActiveCharacters[player] = nil

	-- Clean up spawn state tracking
	self.IsSpawningCharacter[player.UserId] = nil
	self.IsClientSetupComplete[player.UserId] = nil
end

function CharacterService:GetCharacter(player)
	return self.ActiveCharacters[player]
end

function CharacterService:GetAllCharacters()
	return table.clone(self.ActiveCharacters)
end

function CharacterService:SetupHumanoid(characterModel)
	local humanoidRootPart = CharacterLocations:GetHumanoidRootPart(characterModel)
	local head = CharacterLocations:GetHumanoidHead(characterModel)

	if not humanoidRootPart or not head then
		Log:Error("CHARACTER", "Missing HumanoidRootPart or Head for voice chat", {
			Character = characterModel.Name,
			HasRootPart = humanoidRootPart ~= nil,
			HasHead = head ~= nil,
		})
		return false
	end

	-- Get the existing Humanoid instance
	local humanoid = CharacterLocations:GetHumanoidInstance(characterModel)
	if not humanoid then
		Log:Error("CHARACTER", "No Humanoid instance found in character", { Character = characterModel.Name })
		return false
	end

	-- Apply configuration from SystemConfig
	local humanoidConfig = Config.System.Humanoid

	-- Core settings for custom character compatibility
	humanoid.EvaluateStateMachine = humanoidConfig.EvaluateStateMachine
	humanoid.RequiresNeck = humanoidConfig.RequiresNeck
	humanoid.BreakJointsOnDeath = humanoidConfig.BreakJointsOnDeath

	-- Display settings - hide UI elements
	humanoid.HealthDisplayDistance = humanoidConfig.HealthDisplayDistance
	humanoid.NameDisplayDistance = humanoidConfig.NameDisplayDistance
	humanoid.DisplayDistanceType = humanoidConfig.DisplayDistanceType

	-- Health settings
	humanoid.MaxHealth = humanoidConfig.MaxHealth
	humanoid.Health = humanoidConfig.Health

	-- Disable unnecessary states for performance
	for _, state in ipairs(humanoidConfig.DisabledStates) do
		humanoid:SetStateEnabled(state, false)
	end

	-- Make humanoid parts invisible and massless (already anchored from spawn)
	PartUtils:MakePartInvisible(humanoidRootPart)
	PartUtils:MakePartInvisible(head)

	Log:Info("CHARACTER", "Humanoid configured for voice chat", { Character = characterModel.Name })
	return true
end

function CharacterService:GetSpawnPosition()
	-- Check if round system exists and is running
	local roundService = ServiceRegistry:GetService("RoundService")
	if not roundService or not roundService:IsSystemRunning() then
		-- Round system not active, spawn at lobby
		return self:GetLobbySpawnPosition()
	end

	-- Round system is active, check player state
	-- For now, just spawn at lobby (phases will reposition as needed)
	return self:GetLobbySpawnPosition()
end

function CharacterService:GetLobbySpawnPosition()
	-- Try to get lobby spawn through MapLoader
	local MapLoader = require(ServerStorage.Modules.MapLoader)
	local lobbySpawn = MapLoader:GetLobbySpawn()

	if lobbySpawn then
		-- Get random position on lobby spawn part
		local SpawnManager = require(ServerStorage.Modules.SpawnManager)
		local spawnPos = SpawnManager:GetLobbySpawnPosition(lobbySpawn)
		Log:Debug("CHARACTER", "Using lobby spawn position", { Position = spawnPos })
		return spawnPos
	end

	-- Fallback to default position if lobby spawn not found
	Log:Warn("CHARACTER", "Lobby spawn not found, using fallback position")
	return Vector3.new(0, 10, 0)
end

return CharacterService
