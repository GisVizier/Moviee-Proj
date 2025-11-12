local WallJumpUtils = {}

print("========================================")
print("[WALL_JUMP] WallJumpUtils module loaded!")
print("========================================")

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local Config = require(Locations.Modules.Config)
local CharacterLocations = require(Locations.Modules.Systems.Character.CharacterLocations)
local WallDetectionUtils = require(Locations.Modules.Utils.WallDetectionUtils)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local TestMode = require(ReplicatedStorage.TestMode)
local MovementStateManager = require(Locations.Modules.Systems.Movement.MovementStateManager)

--[[
	WallJumpUtils - Utility for wall jumping mechanics

	This module provides wall jump functionality that allows players to jump off walls
	when airborne. The wall jump applies a vertical boost and horizontal boost away from
	the wall, plus an additional boost in the camera direction.

	Usage:
		local success = WallJumpUtils:AttemptWallJump(character, primaryPart, raycastParams, cameraYAngle)
]]

-- Charge system tracking
WallJumpUtils.RemainingCharges = 3 -- Start with full charges
WallJumpUtils.LastChargeUseTime = 0 -- When the last charge was used
WallJumpUtils.CooldownActive = false -- Whether cooldown is currently active
WallJumpUtils.HasResetThisLanding = true -- Track if charges were already reset this landing

--[[
	Attempts to perform a wall jump

	@param character - The character model
	@param primaryPart - The character's primary part (Root)
	@param raycastParams - RaycastParams for wall detection
	@param cameraAngles - Vector2(yaw, pitch) in degrees from CameraController
	@param characterController - Character controller for accessing sprint state and movement direction (optional)

	@return success (boolean) - True if wall jump was executed, false otherwise
	@return wallData (table or nil) - Wall detection data if wall was found
]]
function WallJumpUtils:AttemptWallJump(character, primaryPart, raycastParams, cameraAngles, characterController)
	-- Check if wall jumping is enabled
	if not Config.Gameplay.Character.WallJump.Enabled then
		print("[WALL_JUMP] Wall jumping is disabled in config")
		return false, nil
	end

	-- Validate inputs
	if not character or not primaryPart or not raycastParams then
		print("[WALL_JUMP] Invalid inputs:", character ~= nil, primaryPart ~= nil, raycastParams ~= nil)
		if TestMode.Logging.LogSlidingSystem then
			LogService:Warn("WALL_JUMP", "Invalid inputs for wall jump", {
				HasCharacter = character ~= nil,
				HasPrimaryPart = primaryPart ~= nil,
				HasRaycastParams = raycastParams ~= nil,
			})
		end
		return false, nil
	end

	print("[WALL_JUMP] AttemptWallJump called - starting validation")

	-- Check charge system
	local currentTime = tick()
	local config = Config.Gameplay.Character.WallJump

	-- If on cooldown, check if it's expired and we can refill charges
	if self.CooldownActive then
		local timeSinceCooldownStart = currentTime - self.LastChargeUseTime
		if timeSinceCooldownStart >= config.Cooldown then
			-- Cooldown expired, refill all charges
			self.RemainingCharges = config.MaxCharges
			self.CooldownActive = false
			print("[WALL_JUMP] Cooldown expired - charges refilled to", self.RemainingCharges)
		else
			-- Still on cooldown
			print("[WALL_JUMP] On cooldown:", timeSinceCooldownStart, "/", config.Cooldown, "- No charges available")
			if TestMode.Logging.LogSlidingSystem then
				LogService:Debug("WALL_JUMP", "Wall jump on cooldown", {
					TimeSinceCooldown = timeSinceCooldownStart,
					CooldownRequired = config.Cooldown,
					RemainingCharges = self.RemainingCharges,
				})
			end
			return false, nil
		end
	end

	-- Check if we have charges available
	if self.RemainingCharges <= 0 then
		print("[WALL_JUMP] No charges remaining - activating cooldown")
		self.CooldownActive = true
		return false, nil
	end

	-- Check if player is grounded (wall jump only works when airborne)
	local isGrounded = self:IsCharacterGrounded(character, primaryPart, raycastParams)
	print("[WALL_JUMP] Grounded check:", isGrounded, "RequireAirborne:", Config.Gameplay.Character.WallJump.RequireAirborne)
	if Config.Gameplay.Character.WallJump.RequireAirborne and isGrounded then
		print("[WALL_JUMP] Rejected - player is grounded")
		if TestMode.Logging.LogSlidingSystem then
			LogService:Debug("WALL_JUMP", "Wall jump requires airborne state", {
				IsGrounded = isGrounded,
			})
		end
		return false, nil
	end

	-- Check if player is sprinting (wall jump requires sprint)
	if Config.Gameplay.Character.WallJump.RequireSprinting then
		local isSprinting = characterController and characterController.IsSprinting or false
		print("[WALL_JUMP] Sprint check:", isSprinting, "RequireSprinting:", Config.Gameplay.Character.WallJump.RequireSprinting)
		if not isSprinting then
			print("[WALL_JUMP] Rejected - player is not sprinting")
			if TestMode.Logging.LogSlidingSystem then
				LogService:Debug("WALL_JUMP", "Wall jump requires sprinting", {
					IsSprinting = isSprinting,
				})
			end
			return false, nil
		end
	end

	-- Check if player is in sliding state (wall jump disabled during slide)
	local isSliding = MovementStateManager:IsSliding()
	print("[WALL_JUMP] Sliding check:", isSliding, "ExcludeDuringSlide:", Config.Gameplay.Character.WallJump.ExcludeDuringSlide)
	if Config.Gameplay.Character.WallJump.ExcludeDuringSlide and isSliding then
		print("[WALL_JUMP] Rejected - player is sliding")
		if TestMode.Logging.LogSlidingSystem then
			LogService:Debug("WALL_JUMP", "Wall jump disabled during slide", {
				CurrentState = MovementStateManager:GetCurrentState(),
			})
		end
		return false, nil
	end

	-- Detect walls using 360° radial raycast pattern (same as wall boost system)
	local wallDetected, wallData = self:DetectWallRadial(character, primaryPart, raycastParams)

	if not wallDetected then
		print("[WALL_JUMP] No wall detected using radial detection")
		if TestMode.Logging.LogSlidingSystem then
			LogService:Debug("WALL_JUMP", "No wall detected for wall jump", {
				CameraAngles = cameraAngles,
			})
		end
		return false, nil
	end

	print("[WALL_JUMP] Wall detected! Part:", wallData.Part.Name, "Distance:", wallData.Distance)

	-- Execute wall jump (pass characterController for movement direction)
	self:ExecuteWallJump(primaryPart, wallData, cameraAngles, characterController)

	return true, wallData
end

--[[
	Executes the wall jump by applying velocity

	@param primaryPart - The character's primary part
	@param wallData - Wall detection data from WallDetectionUtils
	@param cameraAngles - Vector2(yaw, pitch) in degrees from CameraController
	@param characterController - Character controller for accessing movement direction (optional)
]]
function WallJumpUtils:ExecuteWallJump(primaryPart, wallData, cameraAngles, characterController)
	local config = Config.Gameplay.Character.WallJump

	-- Get current velocity
	local currentVelocity = primaryPart.AssemblyLinearVelocity

	-- Convert angles from degrees to radians
	local yaw = math.rad(cameraAngles.X) -- Horizontal rotation
	local pitch = math.rad(cameraAngles.Y) -- Vertical rotation (looking up/down)

	-- Calculate horizontal direction from camera yaw
	-- Note: Negative values because of Roblox's coordinate system
	local horizontalDirection = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))

	-- Calculate push away from wall (wall normal is away from wall surface)
	local wallNormal = wallData.Normal
	local wallPushHorizontal = Vector3.new(wallNormal.X, 0, wallNormal.Z).Unit * config.WallPushForce

	-- Calculate base horizontal velocity (camera direction + wall push)
	local horizontalVelocity = (horizontalDirection * config.HorizontalBoost) + wallPushHorizontal

	-- Calculate vertical velocity: base boost + camera pitch influence
	local pitchInfluence = math.sin(pitch) * config.HorizontalBoost * 0.5 -- Pitch adds up to 50% extra vertical influence
	local verticalVelocity = config.VerticalBoost + pitchInfluence

	-- Combine horizontal and vertical components
	local newVelocity = Vector3.new(
		horizontalVelocity.X,
		verticalVelocity,
		horizontalVelocity.Z
	)

	-- Apply velocity
	primaryPart.AssemblyLinearVelocity = newVelocity

	-- Consume a charge
	self.RemainingCharges = self.RemainingCharges - 1
	self.LastChargeUseTime = tick()
	self.HasResetThisLanding = false -- Mark that we've used a charge, allow reset on next landing

	-- If this was the last charge, activate cooldown
	if self.RemainingCharges <= 0 then
		self.CooldownActive = true
		print("[WALL_JUMP] ✓ WALL JUMP EXECUTED! Used last charge - cooldown active. NewVelocity:", newVelocity, "Wall:", wallData.Part.Name)
	else
		print("[WALL_JUMP] ✓ WALL JUMP EXECUTED! Charges remaining:", self.RemainingCharges, "NewVelocity:", newVelocity, "Wall:", wallData.Part.Name)
	end

	-- Trigger wall boost animation (directional based on player input)
	local ServiceRegistry = require(Locations.Modules.Utils.ServiceRegistry)
	local animationController = ServiceRegistry:GetController("AnimationController")
	if animationController and animationController.TriggerWallBoostAnimation then
		-- Get movement input direction from character controller (just like walking animations)
		local movementDirection
		if characterController and characterController.CalculateMovementDirection then
			movementDirection = characterController:CalculateMovementDirection()
		end

		-- Trigger directional wall boost animation
		-- Uses camera direction and movement input (not velocity)
		animationController:TriggerWallBoostAnimation(horizontalDirection, movementDirection)
	end

	if TestMode.Logging.LogSlidingSystem then
		LogService:Info("WALL_JUMP", "Wall jump executed", {
			WallNormal = wallData.Normal,
			WallPosition = wallData.Position,
			WallPart = wallData.Part.Name,
			WallDistance = wallData.Distance,
			HorizontalDirection = horizontalDirection,
			WallPushHorizontal = wallPushHorizontal,
			CameraAngles = cameraAngles,
			Yaw = math.deg(yaw),
			Pitch = math.deg(pitch),
			PitchInfluence = pitchInfluence,
			VerticalVelocity = verticalVelocity,
			PreviousVelocity = currentVelocity,
			NewVelocity = newVelocity,
			RemainingCharges = self.RemainingCharges,
			CooldownActive = self.CooldownActive,
		})
	end
end

--[[
	Detects walls using 360° radial raycast pattern (same method as wall boost system)

	@param character - The character model
	@param primaryPart - The character's primary part
	@param raycastParams - RaycastParams for wall detection

	@return detected (boolean), wallData (table or nil)
]]
function WallJumpUtils:DetectWallRadial(character, primaryPart, raycastParams)
	-- Get Body part for raycasting
	local bodyPart = CharacterLocations:GetBody(character)
	if not bodyPart then
		return false, nil
	end

	-- Ray origin: bottom of body (prevents false positives from walls above head)
	local bodyPosition = bodyPart.Position
	local bodySize = bodyPart.Size
	local rayOrigin = bodyPosition - Vector3.new(0, bodySize.Y / 2, 0)

	-- Detection settings
	local detectionRadius = Config.Gameplay.Character.WallJump.WallDetectionDistance
	local numDirections = 16 -- Number of rays in 360° pattern
	local MIN_WALL_ANGLE = 60 -- Minimum degrees from vertical to be considered a wall

	-- Generate 360° radial directions
	local directions = {}
	for i = 1, numDirections do
		local angle = (i - 1) * (360 / numDirections) -- Evenly spaced: 0°, 22.5°, 45°, etc.
		local radians = math.rad(angle)
		table.insert(directions, Vector3.new(math.sin(radians), 0, math.cos(radians)))
	end

	-- Cast rays in all directions
	for _, direction in ipairs(directions) do
		local ray = workspace:Raycast(rayOrigin, direction * detectionRadius, raycastParams)

		-- Check if we hit something valid
		if ray and not ray.Instance:IsDescendantOf(character) and ray.Instance.CanCollide then
			-- Validate it's actually a wall (vertical surface)
			local surfaceNormal = ray.Normal
			local worldUp = Vector3.new(0, 1, 0)
			local angleFromVertical = math.acos(math.clamp(math.abs(surfaceNormal:Dot(worldUp)), 0, 1))
			local degreesFromVertical = math.deg(angleFromVertical)

			-- Only consider surfaces 60° or more from vertical (excludes slopes, floors, ceilings)
			if degreesFromVertical >= MIN_WALL_ANGLE then
				local wallData = {
					Hit = true,
					Distance = ray.Distance,
					Position = ray.Position,
					Normal = surfaceNormal,
					Part = ray.Instance,
				}

				if TestMode.Logging.LogSlidingSystem then
					LogService:Info("WALL_JUMP", "Wall detected via radial raycast", {
						Distance = ray.Distance,
						Direction = direction,
						HitPart = ray.Instance.Name,
						VerticalAngle = degreesFromVertical,
					})
				end

				return true, wallData
			end
		end
	end

	return false, nil
end

--[[
	Checks if character is grounded using raycast

	@param character - The character model
	@param primaryPart - The character's primary part
	@param raycastParams - RaycastParams for ground detection

	@return isGrounded (boolean)
]]
function WallJumpUtils:IsCharacterGrounded(character, primaryPart, raycastParams)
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
	Resets wall jump charges when landing on the ground
	This should be called when the character becomes grounded
]]
function WallJumpUtils:ResetCharges()
	-- Only reset once per landing to prevent spam
	if self.HasResetThisLanding then
		return
	end

	local config = Config.Gameplay.Character.WallJump
	self.RemainingCharges = config.MaxCharges
	self.CooldownActive = false
	self.HasResetThisLanding = true
	print("[WALL_JUMP] Charges reset - player landed. Full charges:", self.RemainingCharges)
end

return WallJumpUtils
