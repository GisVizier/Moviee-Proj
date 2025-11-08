local SlidingPhysics = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local Config = require(Locations.Modules.Config)
local CharacterLocations = require(Locations.Modules.Systems.Character.CharacterLocations)
local MovementUtils = require(Locations.Modules.Systems.Movement.MovementUtils)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local TestMode = require(ReplicatedStorage.TestMode)
local SlideDirectionDetector = require(Locations.Modules.Utils.SlideDirectionDetector)
local UserSettings = require(Locations.Modules.Systems.Core.UserSettings)

-- Reference to main SlidingSystem (will be set by SlidingSystem:Init)
SlidingPhysics.SlidingSystem = nil

-- Rotation tracking for smooth updates
SlidingPhysics.LastSlideRotationAngle = nil

function SlidingPhysics:Init(slidingSystem)
	self.SlidingSystem = slidingSystem
	self.LastSlideRotationAngle = nil
	LogService:Info("SLIDING", "SlidingPhysics initialized")
end

function SlidingPhysics:GetInitialSlideDirection(originalDirection)
	if
		not self.SlidingSystem.Character
		or not self.SlidingSystem.PrimaryPart
		or not self.SlidingSystem.RaycastParams
	then
		return nil
	end

	-- Get slope from raycast at slide start
	local feetPart = CharacterLocations:GetFeet(self.SlidingSystem.Character) or self.SlidingSystem.PrimaryPart
	local feetPosition = feetPart.Position
	local feetSize = feetPart.Size
	local bottomOfFeet = feetPosition - Vector3.new(0, feetSize.Y / 2, 0)
	local rayOrigin = bottomOfFeet + Vector3.new(0, Config.Gameplay.Sliding.GroundCheckOffset, 0)
	local rayDirection = Vector3.new(0, -Config.Gameplay.Sliding.GroundCheckDistance, 0)

	local result = workspace:Raycast(rayOrigin, rayDirection, self.SlidingSystem.RaycastParams)
	if not result then
		return nil
	end

	-- Calculate slope angle
	local surfaceNormal = result.Normal
	local worldUp = Vector3.new(0, 1, 0)
	local slopeAngle = math.acos(math.clamp(surfaceNormal:Dot(worldUp), -1, 1))
	local slopeDegrees = math.deg(slopeAngle)

	-- Only adjust direction on significant slopes
	if slopeDegrees < Config.Gameplay.Sliding.SlopeThreshold then
		return nil
	end

	-- Calculate true downhill direction
	local slopeGradient = Vector3.new(surfaceNormal.X, 0, surfaceNormal.Z)
	if slopeGradient.Magnitude == 0 then
		return nil
	end

	local downhillDirection = slopeGradient.Unit -- Gradient points downhill when normalized

	-- Check if original direction is reasonably aligned with downhill
	local alignment = downhillDirection:Dot(originalDirection.Unit)

	-- If sliding reasonably downhill (>30% aligned), use pure downhill direction
	-- This prevents the "forward then down" issue
	if alignment > 0.3 then
		return downhillDirection
	end

	-- Otherwise, keep original direction
	return nil
end

function SlidingPhysics:GetInitialSlopeVelocityBoost()
	if
		not self.SlidingSystem.Character
		or not self.SlidingSystem.PrimaryPart
		or not self.SlidingSystem.RaycastParams
	then
		return 0
	end

	-- Get slope angle for initial boost calculation
	local feetPart = CharacterLocations:GetFeet(self.SlidingSystem.Character) or self.SlidingSystem.PrimaryPart
	local feetPosition = feetPart.Position
	local feetSize = feetPart.Size
	local bottomOfFeet = feetPosition - Vector3.new(0, feetSize.Y / 2, 0)
	local rayOrigin = bottomOfFeet + Vector3.new(0, Config.Gameplay.Sliding.GroundCheckOffset, 0)
	local rayDirection = Vector3.new(0, -Config.Gameplay.Sliding.GroundCheckDistance, 0)

	local result = workspace:Raycast(rayOrigin, rayDirection, self.SlidingSystem.RaycastParams)
	if not result then
		return 0
	end

	-- Calculate slope angle
	local surfaceNormal = result.Normal
	local worldUp = Vector3.new(0, 1, 0)
	local slopeAngle = math.acos(math.clamp(surfaceNormal:Dot(worldUp), -1, 1))
	local slopeDegrees = math.deg(slopeAngle)

	-- Only boost on steeper slopes for immediate downhill feeling
	if slopeDegrees > Config.Gameplay.Sliding.SlopeThreshold * 2 then -- Double threshold for initial boost
		local slopeStrength = (slopeDegrees - Config.Gameplay.Sliding.SlopeThreshold * 2)
			/ (90 - Config.Gameplay.Sliding.SlopeThreshold * 2)
		slopeStrength = math.clamp(slopeStrength, 0, 1)
		return slopeStrength * 15 -- Up to 15 extra velocity for steep slopes
	end

	return 0
end

function SlidingPhysics:CalculateSlopeMultiplierChange(deltaTime, slideConfig)
	if
		not self.SlidingSystem.Character
		or not self.SlidingSystem.PrimaryPart
		or not self.SlidingSystem.RaycastParams
	then
		return 0
	end

	-- Update previous Y position tracking
	local currentY = self.SlidingSystem.PrimaryPart.Position.Y
	self.SlidingSystem.PreviousY = currentY

	-- Get slope angle from raycast for steepness calculation (always use main Sliding config)
	local groundRay = workspace:Raycast(
		self.SlidingSystem.PrimaryPart.Position,
		-self.SlidingSystem.PrimaryPart.CFrame.UpVector * Config.Gameplay.Sliding.GroundCheckDistance,
		self.SlidingSystem.RaycastParams
	)

	if not groundRay then
		return 0
	end

	-- Calculate slope information
	local surfaceNormal = groundRay.Normal
	local worldUp = Vector3.new(0, 1, 0)
	local slopeAngle = math.acos(math.clamp(surfaceNormal:Dot(worldUp), -1, 1))
	local slopeSteepness = math.deg(slopeAngle)

	-- Use slope angle to determine terrain type (not position change)
	if slopeSteepness <= slideConfig.SlopeThreshold then
		-- On flat ground - apply forward deceleration
		return -slideConfig.SpeedChangeRates.Forward * deltaTime
	else
		-- On a slope - use graduated alignment system to prevent zigzag exploitation
		-- Calculate slope's downhill direction
		local gravity = Vector3.new(0, -1, 0)
		local slopeDownhillDirection = (gravity - gravity:Dot(surfaceNormal) * surfaceNormal).Unit

		-- Get alignment with downhill direction (-1 = uphill, 0 = across, +1 = downhill)
		local movementAlignment = self.SlidingSystem.SlideDirection:Dot(slopeDownhillDirection)

		-- Calculate alignment strength (how directly aligned we are)
		local alignmentStrength = math.abs(movementAlignment)

		if movementAlignment > 0 then
			-- Moving downhill - blend between cross-slope resistance and downhill acceleration
			-- The more aligned with downhill, the more acceleration we get
			local downhillFactor = slopeSteepness / slideConfig.SlopeSteepnessScaling.Downhill
			downhillFactor = math.clamp(downhillFactor, 1, 3)

			-- Give meaningful downhill acceleration even when not perfectly aligned
			-- Use a minimum base acceleration for steep downhill movement
			local minimumDownhillStrength = math.max(0.4, alignmentStrength) -- At least 40% acceleration
			local accelerationAmount = slideConfig.SpeedChangeRates.Downward * downhillFactor * minimumDownhillStrength
			-- Cross-slope resistance when not aligned
			local resistanceAmount = -slideConfig.SpeedChangeRates.CrossSlope * (1 - alignmentStrength)

			return (accelerationAmount + resistanceAmount) * deltaTime
		else
			-- Moving uphill - blend between cross-slope resistance and uphill deceleration
			-- The more aligned with uphill, the more deceleration we get
			-- Scale deceleration by slope steepness - steeper slopes = much more deceleration
			local uphillFactor = slopeSteepness / slideConfig.SlopeSteepnessScaling.Uphill
			uphillFactor = math.clamp(uphillFactor, 1, 3)

			local decelerationAmount = -slideConfig.SpeedChangeRates.Upward * alignmentStrength * uphillFactor
			-- Cross-slope resistance when not aligned
			local resistanceAmount = -slideConfig.SpeedChangeRates.CrossSlope * (1 - alignmentStrength)

			-- Take the stronger of the two forces (both are negative)
			return math.min(decelerationAmount, resistanceAmount) * deltaTime
		end
	end
end

function SlidingPhysics:ApplySlideVelocity(deltaTime)
	if not self.SlidingSystem.PrimaryPart then
		return
	end

	-- Apply velocity directly like the original system
	local slideVelocityVector = self.SlidingSystem.SlideDirection * self.SlidingSystem.SlideVelocity

	-- Get current Y velocity to preserve gravity/jumping
	local currentVelocity = self.SlidingSystem.PrimaryPart.AssemblyLinearVelocity

	-- Add slope adhesion for better ground-hugging like original
	local yVelocity = currentVelocity.Y

	-- Check for ground and apply slope adhesion
	local groundRay = workspace:Raycast(
		self.SlidingSystem.PrimaryPart.Position,
		-self.SlidingSystem.PrimaryPart.CFrame.UpVector * Config.Gameplay.Sliding.GroundCheckDistance,
		self.SlidingSystem.RaycastParams
	)

	if groundRay then
		local groundNormal = groundRay.Normal
		local slopeAngle = math.acos(math.clamp(groundNormal:Dot(Vector3.new(0, 1, 0)), -1, 1))
		local slopeDegrees = math.deg(slopeAngle)

		-- Apply slight downward force on slopes for better adhesion (now deltaTime-scaled)
		if slopeDegrees > 2 then
			local adhesionStrength = math.sin(slopeAngle) * 1.2
			yVelocity = yVelocity - (adhesionStrength * deltaTime)
		end
	end

	-- Use BodyVelocity instead of direct velocity setting to respect collisions
	local bodyVel = self.SlidingSystem.PrimaryPart:FindFirstChild("SlideBodyVelocity")
	if not bodyVel then
		bodyVel = Instance.new("BodyVelocity")
		bodyVel.Name = "SlideBodyVelocity"
		bodyVel.Parent = self.SlidingSystem.PrimaryPart
	end

	-- Set MaxForce to allow XZ movement but preserve Y for gravity
	bodyVel.MaxForce = Vector3.new(40000, 0, 40000)
	-- Set new velocity (preserve/modify Y, replace XZ)
	bodyVel.Velocity = Vector3.new(slideVelocityVector.X, yVelocity, slideVelocityVector.Z)
end

function SlidingPhysics:UpdateSlideDirection()
	if not self.SlidingSystem.CameraController then
		return
	end

	-- Get current camera angle
	local cameraAngles = self.SlidingSystem.CameraController:GetCameraAngles()
	local currentCameraAngle = cameraAngles.X

	-- Calculate total camera turn since slide started (not since last frame)
	local totalCameraTurn = currentCameraAngle - self.SlidingSystem.LastCameraAngle

	-- Wrap total angle to handle crossing 360/0 boundary
	if totalCameraTurn > 180 then
		totalCameraTurn = totalCameraTurn - 360
	elseif totalCameraTurn < -180 then
		totalCameraTurn = totalCameraTurn + 360
	end

	-- Convert total camera turn to steering direction
	local steeringAngle = math.rad(totalCameraTurn)

	-- Calculate original slide direction angle (use stored original direction)
	local originalSlideAngle =
		math.atan2(self.SlidingSystem.OriginalSlideDirection.X, self.SlidingSystem.OriginalSlideDirection.Z)

	-- Apply total steering to original direction (locked steering)
	local newAngle = originalSlideAngle + steeringAngle

	-- SET NEW DIRECTION based on original + total steering
	self.SlidingSystem.SlideDirection = Vector3.new(math.sin(newAngle), 0, math.cos(newAngle))
end

function SlidingPhysics:CheckGroundedForSliding()
	if
		not self.SlidingSystem.Character
		or not self.SlidingSystem.PrimaryPart
		or not self.SlidingSystem.RaycastParams
	then
		return false
	end

	-- Use the same grounded check as normal movement for consistency and efficiency
	return MovementUtils:CheckGrounded(
		self.SlidingSystem.Character,
		self.SlidingSystem.PrimaryPart,
		self.SlidingSystem.RaycastParams
	)
end

function SlidingPhysics:UpdateSlideRotation()
	if not self.SlidingSystem.AlignOrientation or not self.SlidingSystem.CameraController then
		return
	end

	-- Get camera direction
	local cameraAngles = self.SlidingSystem.CameraController:GetCameraAngles()
	local cameraDirAngle = math.rad(cameraAngles.X)
	local cameraDirection = Vector3.new(math.sin(cameraDirAngle), 0, math.cos(cameraDirAngle))

	-- Determine rotation based on slide type (backward slides face camera)
	local targetYAngle =
		SlideDirectionDetector:GetSlideRotationAngle(cameraDirection, self.SlidingSystem.SlideDirection)

	-- Update rotation and track for next frame (removed threshold - always update for responsive feel)
	self.LastSlideRotationAngle = targetYAngle
	MovementUtils:SetCharacterRotation(self.SlidingSystem.AlignOrientation, targetYAngle)
end


function SlidingPhysics:CheckWallDetection(isAirborne)
	if
		not self.SlidingSystem.Character
		or not self.SlidingSystem.PrimaryPart
		or not self.SlidingSystem.RaycastParams
	then
		return false
	end

	-- Only check walls when sliding
	local MovementStateManager = require(Locations.Modules.Systems.Movement.MovementStateManager)
	if not MovementStateManager:IsSliding() then
		return false
	end

	-- Get Body part center for raycasting
	local bodyPart = CharacterLocations:GetBody(self.SlidingSystem.Character) or self.SlidingSystem.PrimaryPart
	local rayOrigin = bodyPart.Position
	local rayDistance = Config.Gameplay.Sliding.WallDetection.RayDistance

	-- Cast multiple rays in a cone around the slide direction for better coverage
	local slideDirection = self.SlidingSystem.SlideDirection
	local directions = {}

	-- Main direction (straight ahead in slide direction)
	table.insert(directions, slideDirection)

	-- Add angled rays to left and right (±15° and ±30°) for wider detection
	local slideAngle = math.atan2(slideDirection.X, slideDirection.Z)
	for _, angleOffset in ipairs({ -30, -15, 15, 30 }) do
		local radianOffset = math.rad(angleOffset)
		local newAngle = slideAngle + radianOffset
		table.insert(directions, Vector3.new(math.sin(newAngle), 0, math.cos(newAngle)))
	end

	-- Check each direction for walls
	for _, direction in ipairs(directions) do
		local ray = workspace:Raycast(rayOrigin, direction * rayDistance, self.SlidingSystem.RaycastParams)

		-- Check if we hit something that isn't part of our character and is collidable
		if ray and not ray.Instance:IsDescendantOf(self.SlidingSystem.Character) and ray.Instance.CanCollide then
			-- Check if the surface is actually a wall (vertical/near-vertical surface)
			local surfaceNormal = ray.Normal
			local worldUp = Vector3.new(0, 1, 0)
			local angleFromVertical = math.acos(math.clamp(math.abs(surfaceNormal:Dot(worldUp)), 0, 1))
			local degreesFromVertical = math.deg(angleFromVertical)

			-- Only consider it a wall if the surface is within the configured degrees of vertical
			-- This excludes slopes, floors, and ceilings
			if degreesFromVertical >= Config.Gameplay.Sliding.WallDetection.MinWallAngle then
				-- Calculate the angle between slide direction and wall surface
				-- We want to know: are we sliding parallel to the wall, or into it?

				-- Wall normal points AWAY from wall, so negate it to get "into wall" direction
				local intoWallDirection = -surfaceNormal

				-- Calculate angle between slide direction and "into wall" direction
				local dotProduct = slideDirection:Dot(intoWallDirection)
				local angleTowardsWall = math.deg(math.acos(math.clamp(dotProduct, -1, 1)))

				-- angleTowardsWall interpretation:
				-- 0° = sliding directly into wall (head-on crash)
				-- 45° = sliding at 45° angle toward wall
				-- 90° = sliding perfectly parallel to wall (grazing it)
				-- 135° = sliding away from wall at angle
				-- 180° = sliding directly away from wall

				-- Cancel slide if sliding too close to head-on into wall
				-- angleTowardsWall: 0° = head-on crash, 90° = parallel to wall
				-- MaxSlidingAngle controls threshold:
				--   - Low value (5-20°) = Only cancel near head-on (more lenient)
				--   - High value (60-80°) = Cancel even at shallow angles (stricter)
				local maxAllowedAngle = Config.Gameplay.Sliding.WallDetection.MaxSlidingAngle

				if angleTowardsWall <= maxAllowedAngle then
					if TestMode.Logging.LogSlidingSystem then
						local statusText = isAirborne and "airborne" or "grounded"
						LogService:Info(
							"SLIDING",
							"Wall collision while " .. statusText .. " - too head-on, canceling slide",
							{
								Distance = ray.Distance,
								Direction = direction,
								HitPart = ray.Instance.Name,
								WallVerticalAngle = degreesFromVertical,
								AngleTowardsWall = angleTowardsWall,
								MaxAllowedAngle = maxAllowedAngle,
								IsAirborne = isAirborne,
							}
						)
					end
					return true
				elseif TestMode.Logging.LogSlidingSystem then
					local statusText = isAirborne and "airborne" or "grounded"
					LogService:Debug("SLIDING", statusText .. " wall detected but sliding angle OK - allowing slide", {
						Distance = ray.Distance,
						Direction = direction,
						HitPart = ray.Instance.Name,
						WallVerticalAngle = degreesFromVertical,
						AngleTowardsWall = angleTowardsWall,
						MaxAllowedAngle = maxAllowedAngle,
						IsAirborne = isAirborne,
					})
				end
			elseif TestMode.Logging.LogSlidingSystem then
				local statusText = isAirborne and "airborne" or "grounded"
				LogService:Debug("SLIDING", statusText .. " surface ignored - not vertical enough", {
					Distance = ray.Distance,
					Direction = direction,
					HitPart = ray.Instance.Name,
					SurfaceAngle = degreesFromVertical,
					IsAirborne = isAirborne,
				})
			end
		end
	end

	return false
end

function SlidingPhysics:CheckWallCollisionAndStop(characterController)
	-- Check for wall collision while sliding (works for both airborne and grounded)
	local wallDetected = self:CheckWallDetection(self.SlidingSystem.IsAirborne)

	if wallDetected then
		if TestMode.Logging.LogSlidingSystem then
			local statusText = self.SlidingSystem.IsAirborne and "airborne" or "grounded"
			LogService:Info("SLIDING", "Wall collision detected while " .. statusText .. " - transitioning to crouch", {
				SlideVelocity = self.SlidingSystem.SlideVelocity,
			})
		end

		local MovementStateManager = require(Locations.Modules.Systems.Movement.MovementStateManager)

		-- Stop slide and transition to crouch (same as normal slide ending)
		if MovementStateManager:IsSliding() then
			self.SlidingSystem:StopSlide(true, false) -- true = transition to crouch, false = keep visual crouch
			if TestMode.Logging.LogSlidingSystem then
				LogService:Info("SLIDING", "Wall collision: Transitioned to crouch from slide")
			end
		end

		-- Set up automatic crouch state so player can uncrouch when they release crouch button
		if characterController and characterController.HandleAutomaticCrouchAfterSlide then
			characterController:HandleAutomaticCrouchAfterSlide()
		end

		return true
	end

	return false
end

return SlidingPhysics
