local DoubleJumpUtils = {}

print("========================================")
print("[DOUBLE_JUMP] DoubleJumpUtils module loaded!")
print("========================================")

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local Config = require(Locations.Modules.Config)
local CharacterLocations = require(Locations.Modules.Systems.Character.CharacterLocations)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local TestMode = require(ReplicatedStorage.TestMode)
local MovementStateManager = require(Locations.Modules.Systems.Movement.MovementStateManager)

--[[
	DoubleJumpUtils - Utility for double jumping mechanics

	This module provides double jump functionality that allows players to jump again
	while airborne. The double jump applies a vertical boost and a small horizontal
	boost in the current movement direction.

	Usage:
		local success = DoubleJumpUtils:AttemptDoubleJump(character, primaryPart, raycastParams, movementInput, cameraYAngle)
]]

-- Charge system tracking
DoubleJumpUtils.RemainingCharges = 1 -- Start with full charges (1 = single double jump)
DoubleJumpUtils.HasResetThisLanding = true -- Track if charges were already reset this landing

--[[
	Attempts to perform a double jump

	@param character - The character model
	@param primaryPart - The character's primary part (Root)
	@param raycastParams - RaycastParams for ground detection
	@param cameraAngles - Vector2(yaw, pitch) in degrees from CameraController

	@return success (boolean) - True if double jump was executed, false otherwise
]]
function DoubleJumpUtils:AttemptDoubleJump(character, primaryPart, raycastParams, cameraAngles)
	-- Check if double jumping is enabled
	if not Config.Gameplay.Character.DoubleJump.Enabled then
		print("[DOUBLE_JUMP] Double jumping is disabled in config")
		return false
	end

	-- Validate inputs
	if not character or not primaryPart or not raycastParams then
		print("[DOUBLE_JUMP] Invalid inputs:", character ~= nil, primaryPart ~= nil, raycastParams ~= nil)
		if TestMode.Logging.LogSlidingSystem then
			LogService:Warn("DOUBLE_JUMP", "Invalid inputs for double jump", {
				HasCharacter = character ~= nil,
				HasPrimaryPart = primaryPart ~= nil,
				HasRaycastParams = raycastParams ~= nil,
			})
		end
		return false
	end

	print("[DOUBLE_JUMP] AttemptDoubleJump called - starting validation")

	-- Check if we have charges available
	if self.RemainingCharges <= 0 then
		print("[DOUBLE_JUMP] No charges remaining - double jump not available")
		if TestMode.Logging.LogSlidingSystem then
			LogService:Debug("DOUBLE_JUMP", "No double jump charges remaining", {
				RemainingCharges = self.RemainingCharges,
			})
		end
		return false
	end

	-- Check if player is grounded (double jump only works when airborne)
	local isGrounded = self:IsCharacterGrounded(character, primaryPart, raycastParams)
	print("[DOUBLE_JUMP] Grounded check:", isGrounded, "RequireAirborne:", Config.Gameplay.Character.DoubleJump.RequireAirborne)
	if Config.Gameplay.Character.DoubleJump.RequireAirborne and isGrounded then
		print("[DOUBLE_JUMP] Rejected - player is grounded")
		if TestMode.Logging.LogSlidingSystem then
			LogService:Debug("DOUBLE_JUMP", "Double jump requires airborne state", {
				IsGrounded = isGrounded,
			})
		end
		return false
	end

	-- Check if player is in sliding state (double jump disabled during slide)
	local isSliding = MovementStateManager:IsSliding()
	print("[DOUBLE_JUMP] Sliding check:", isSliding, "ExcludeDuringSlide:", Config.Gameplay.Character.DoubleJump.ExcludeDuringSlide)
	if Config.Gameplay.Character.DoubleJump.ExcludeDuringSlide and isSliding then
		print("[DOUBLE_JUMP] Rejected - player is sliding")
		if TestMode.Logging.LogSlidingSystem then
			LogService:Debug("DOUBLE_JUMP", "Double jump disabled during slide", {
				CurrentState = MovementStateManager:GetCurrentState(),
			})
		end
		return false
	end

	print("[DOUBLE_JUMP] All checks passed! Executing double jump")

	-- Execute double jump
	self:ExecuteDoubleJump(primaryPart, cameraAngles)

	return true
end

--[[
	Executes the double jump by applying velocity

	@param primaryPart - The character's primary part
	@param cameraAngles - Vector2(yaw, pitch) in degrees from CameraController
]]
function DoubleJumpUtils:ExecuteDoubleJump(primaryPart, cameraAngles)
	local config = Config.Gameplay.Character.DoubleJump

	-- Get current velocity
	local currentVelocity = primaryPart.AssemblyLinearVelocity

	-- Convert angles from degrees to radians
	local yaw = math.rad(cameraAngles.X) -- Horizontal rotation
	local pitch = math.rad(cameraAngles.Y) -- Vertical rotation (looking up/down)

	-- Calculate horizontal direction from camera yaw
	-- Note: Negative values because of Roblox's coordinate system
	local horizontalDirection = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))

	-- Calculate horizontal velocity boost (camera direction boost)
	local horizontalBoost = horizontalDirection * config.HorizontalBoost

	-- Calculate vertical velocity: base boost + camera pitch influence
	local pitchInfluence = math.sin(pitch) * config.HorizontalBoost * 0.5 -- Pitch adds up to 50% extra vertical influence
	local verticalVelocity = config.VerticalBoost + pitchInfluence

	-- Combine horizontal and vertical components
	-- PRESERVE existing horizontal momentum and ADD the camera-direction boost
	local newVelocity = Vector3.new(
		currentVelocity.X + horizontalBoost.X,
		verticalVelocity,
		currentVelocity.Z + horizontalBoost.Z
	)

	-- Apply velocity
	primaryPart.AssemblyLinearVelocity = newVelocity

	-- Consume a charge
	self.RemainingCharges = self.RemainingCharges - 1
	self.HasResetThisLanding = false -- Mark that we've used a charge, allow reset on next landing

	print("[DOUBLE_JUMP] ✓ DOUBLE JUMP EXECUTED! Charges remaining:", self.RemainingCharges, "NewVelocity:", newVelocity)

	-- Trigger jump animation
	local ServiceRegistry = require(Locations.Modules.Utils.ServiceRegistry)
	local animationController = ServiceRegistry:GetController("AnimationController")
	if animationController and animationController.TriggerJumpAnimation then
		animationController:TriggerJumpAnimation()
	end

	if TestMode.Logging.LogSlidingSystem then
		LogService:Info("DOUBLE_JUMP", "Double jump executed", {
			HorizontalDirection = horizontalDirection,
			CameraAngles = cameraAngles,
			Yaw = math.deg(yaw),
			Pitch = math.deg(pitch),
			PitchInfluence = pitchInfluence,
			VerticalVelocity = verticalVelocity,
			PreviousVelocity = currentVelocity,
			NewVelocity = newVelocity,
			RemainingCharges = self.RemainingCharges,
		})
	end
end

--[[
	Checks if character is grounded using raycast

	@param character - The character model
	@param primaryPart - The character's primary part
	@param raycastParams - RaycastParams for ground detection

	@return isGrounded (boolean)
]]
function DoubleJumpUtils:IsCharacterGrounded(character, primaryPart, raycastParams)
	local feetPart = CharacterLocations:GetFeet(character)
	if not feetPart then
		return false
	end

	-- Use same ground detection logic as character controller
	local rayOrigin = feetPart.Position - Vector3.new(0, feetPart.Size.Y / 2, 0)
	local rayDirection = Vector3.new(0, -1, 0)
	local rayDistance = Config.Gameplay.Character.GroundRayDistance + Config.Gameplay.Character.GroundRayOffset

	local ray = workspace:Raycast(rayOrigin, rayDirection * rayDistance, raycastParams)

	return ray ~= nil
end

--[[
	Resets double jump charges when landing on the ground
	This should be called when the character becomes grounded
]]
function DoubleJumpUtils:ResetCharges()
	-- Only reset once per landing to prevent spam
	if self.HasResetThisLanding then
		return
	end

	local config = Config.Gameplay.Character.DoubleJump
	self.RemainingCharges = config.MaxCharges
	self.HasResetThisLanding = true
	print("[DOUBLE_JUMP] Charges reset - player landed. Full charges:", self.RemainingCharges)
end

return DoubleJumpUtils
