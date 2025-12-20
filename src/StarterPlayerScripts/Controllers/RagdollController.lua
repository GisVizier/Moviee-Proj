--[[
	RagdollController.lua

	Client-side controller for testing the ragdoll system.
	Handles P key input to toggle ragdoll on/off for the local player.

	This is a testing controller - ragdoll triggers (death, explosions, etc.)
	should be implemented separately once the ragdoll system is proven to work.
]]

local RagdollController = {}

-- Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local RagdollSystem = require(Locations.Modules.Systems.Character.RagdollSystem)
local RigManager = require(Locations.Modules.Systems.Character.RigManager)
local CharacterLocations = require(Locations.Modules.Systems.Character.CharacterLocations)
local LogService = require(Locations.Modules.Systems.Core.LogService)

-- Constants
local LocalPlayer = Players.LocalPlayer
local RAGDOLL_KEY = Enum.KeyCode.P

-- State
local Character = nil
local Connection = nil

function RagdollController:Init()
	LogService:Info("RAGDOLL", "RagdollController initialized")

	-- Initialize RigManager
	RigManager:Init()

	-- Connect to character spawning
	LocalPlayer.CharacterAdded:Connect(function(newCharacter)
		self:OnCharacterAdded(newCharacter)
	end)

	-- Setup for existing character
	if LocalPlayer.Character then
		self:OnCharacterAdded(LocalPlayer.Character)
	end

	-- Setup input handling
	self:SetupInput()

	-- Cleanup all rigs when player leaves (optional, keeps game clean)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		if player == LocalPlayer then
			RigManager:CleanupPlayerRigs(LocalPlayer)
		end
	end)
end

function RagdollController:OnCharacterAdded(newCharacter)
	Character = newCharacter

	LogService:Debug("RAGDOLL", "Character added", {
		CharacterName = Character.Name
	})

	-- Cleanup ragdoll on character removal
	Character:GetPropertyChangedSignal("Parent"):Connect(function()
		if not Character.Parent then
			RagdollSystem:Cleanup(Character)
		end
	end)
end

function RagdollController:SetupInput()
	-- Only setup input on PC (keyboard available)
	if not UserInputService.KeyboardEnabled then
		return
	end

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end

		if input.KeyCode == RAGDOLL_KEY then
			self:ToggleRagdoll()
		end
	end)

	LogService:Info("RAGDOLL", "Ragdoll input setup complete (Press P to toggle)")
end

function RagdollController:ToggleRagdoll()
	if not Character then
		LogService:Warn("RAGDOLL", "No character to ragdoll")
		return
	end

	-- Get rig from RigContainer
	local rig = CharacterLocations:GetRig(Character)
	if not rig then
		LogService:Warn("RAGDOLL", "No Rig found for character")
		return
	end

	if RagdollSystem:IsRagdolled(Character) then
		-- Unragdoll
		local success = RagdollSystem:UnragdollCharacter(Character)
		if success then
			LogService:Info("RAGDOLL", "Unragdolled character")
		end
	else
		-- Ragdoll with some initial velocity for testing
		local root = Character.PrimaryPart
		local velocity = Vector3.new(0, 0, 0)

		-- Use current velocity if character is moving
		if root then
			velocity = root.AssemblyLinearVelocity
		end

		local success = RagdollSystem:RagdollCharacter(Character, {
			Velocity = velocity,
			-- Optional: Add some spin for dramatic effect
			-- AngularVelocity = Vector3.new(math.random(-5, 5), math.random(-5, 5), math.random(-5, 5))
		})

		if success then
			LogService:Info("RAGDOLL", "Ragdolled character")
		end
	end
end

return RagdollController
