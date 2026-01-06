local AnimationService = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local RemoteEvents = require(Locations.Modules.RemoteEvents)
local Config = require(Locations.Modules.Config)
local Log = require(Locations.Modules.Systems.Core.LogService)

-- State tracking
AnimationService.CharacterAnimators = {} -- [character] = Animator instance
AnimationService.PlayerAnimationStates = {} -- [player] = {currentState, isMoving}

function AnimationService:Init()
	Log:RegisterCategory("ANIMATION", "Animation system and replication")

	-- Listen for Players service to track character spawns
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(character)
			self:OnCharacterSpawned(player, character)
		end)

		player.CharacterRemoving:Connect(function(character)
			self:OnCharacterRemoving(player, character)
		end)
	end)

	-- Handle existing players
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			self:OnCharacterSpawned(player, player.Character)
		end

		player.CharacterAdded:Connect(function(character)
			self:OnCharacterSpawned(player, character)
		end)

		player.CharacterRemoving:Connect(function(character)
			self:OnCharacterRemoving(player, character)
		end)
	end


	Log:Debug("ANIMATION", "AnimationService initialized")
end

function AnimationService:OnCharacterSpawned(player, character)
	if not character then
		Log:Warn("ANIMATION", "Character not found for player", { Player = player.Name })
		return
	end

	-- NOTE: Server-side animation system only tracks state and relays to clients
	-- Server doesn't create Animators - clients create them on the Rig's Humanoid
	-- when setting up visual characters (ClientCharacterSetup)

	-- Initialize player animation state tracking
	self.PlayerAnimationStates[player] = {
		currentState = "Walking", -- Default state
		isMoving = false,
	}

	Log:Info("ANIMATION", "Initialized animation state tracking for player", { Player = player.Name })
end

function AnimationService:OnCharacterRemoving(player, character)
	if character then
		self.CharacterAnimators[character] = nil
	end

	self.PlayerAnimationStates[player] = nil

	Log:Debug("ANIMATION", "Cleaned up Animator for player", { Player = player.Name })
end

function AnimationService:OnAnimationStateChanged(player, animationName, category, variantIndex)
	-- Validate player and animation
	if not player or not animationName then
		Log:Warn("ANIMATION", "Invalid animation change", {
			Player = player and player.Name or "nil",
			Animation = animationName,
		})
		return
	end

	-- Default category to "State" if not provided
	category = category or "State"

	-- Update state tracking
	if not self.PlayerAnimationStates[player] then
		self.PlayerAnimationStates[player] = {}
	end

	self.PlayerAnimationStates[player].currentAnimation = animationName
	self.PlayerAnimationStates[player].currentCategory = category
	self.PlayerAnimationStates[player].variantIndex = variantIndex

	-- Replicate to other clients if enabled
	if Config.Animation.Replication.ReplicateMovementStates then
		-- Fire to all OTHER clients (exclude sender - they already played it locally)
		for _, otherPlayer in ipairs(Players:GetPlayers()) do
			if otherPlayer ~= player then
				RemoteEvents:FireClient("PlayAnimation", otherPlayer, player, animationName, category, variantIndex)
			end
		end

		Log:Debug("ANIMATION", "Replicated animation", {
			Player = player.Name,
			Animation = animationName,
			Category = category,
			VariantIndex = variantIndex,
		})
	end
end

function AnimationService:GetAnimator(character)
	return self.CharacterAnimators[character]
end

function AnimationService:GetPlayerAnimationState(player)
	return self.PlayerAnimationStates[player]
end

-- Manual animation trigger (for actions like Hit)
function AnimationService:PlayAnimationForPlayer(player, animationName)
	if not Config.Animation.Replication.ReplicateActions then
		return
	end

	-- Fire to ALL clients (including the player who triggered it)
	RemoteEvents:FireAllClients("PlayAnimation", player, animationName, false)

	Log:Debug("ANIMATION", "Triggered animation for player", {
		Player = player.Name,
		Animation = animationName,
	})
end

return AnimationService
