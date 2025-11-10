local WallBoostDirectionDetector = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local Config = require(Locations.Modules.Config)

--[[
	Determines which directional wall boost animation to play based on the angle
	between camera direction and movement direction at the time of wall jump.

	Zones (similar to walk animations):
	- Forward: Moving forward or backward (0° to ~90° and 270° to 360°)
	- Right: Moving right relative to camera (~90° to ~180°)
	- Left: Moving left relative to camera (~180° to ~270°)

	Returns: "Forward", "Left", or "Right"
]]
function WallBoostDirectionDetector:GetWallBoostAnimationType(cameraDirection, movementDirection)
	if not cameraDirection or not movementDirection then
		return "Forward" -- Default fallback
	end

	-- Normalize directions to XZ plane (ignore Y component)
	local cameraDirXZ = Vector3.new(cameraDirection.X, 0, cameraDirection.Z)
	local moveDirXZ = Vector3.new(movementDirection.X, 0, movementDirection.Z)

	-- Handle zero vectors
	if cameraDirXZ.Magnitude < 0.01 or moveDirXZ.Magnitude < 0.01 then
		return "Forward" -- Default fallback
	end

	cameraDirXZ = cameraDirXZ.Unit
	moveDirXZ = moveDirXZ.Unit

	-- Calculate camera angle and movement angle
	local cameraAngle = math.atan2(cameraDirXZ.X, cameraDirXZ.Z)
	local moveAngle = math.atan2(moveDirXZ.X, moveDirXZ.Z)

	-- Calculate relative angle (how much the movement direction differs from camera direction)
	local relativeAngle = moveAngle - cameraAngle

	-- Normalize to -180 to 180 range
	while relativeAngle > math.pi do
		relativeAngle = relativeAngle - 2 * math.pi
	end
	while relativeAngle < -math.pi do
		relativeAngle = relativeAngle + 2 * math.pi
	end

	-- Convert to degrees and make positive (0-360 range)
	local angleDegrees = math.deg(relativeAngle)
	if angleDegrees < 0 then
		angleDegrees = angleDegrees + 360
	end

	-- Wall boost animation zones (simplified to 3 animations)
	-- 0° = moving in camera direction (forward)
	-- 180° = moving opposite to camera (backward, but uses forward animation)
	-- 90° = moving right
	-- 270° = moving left

	-- Forward/Backward zone: 0-90° and 270-360° (includes forward and backward movement)
	if angleDegrees <= 90 or angleDegrees >= 270 then
		return "Forward"
	-- Right zone: 90-180°
	elseif angleDegrees > 90 and angleDegrees <= 180 then
		return "Right"
	-- Left zone: 180-270°
	else
		return "Left"
	end
end

--[[
	Gets the animation name for the current wall boost direction.

	Returns: "WallBoostForward", "WallBoostLeft", or "WallBoostRight"
]]
function WallBoostDirectionDetector:GetWallBoostAnimationName(cameraDirection, movementDirection)
	local animationType = self:GetWallBoostAnimationType(cameraDirection, movementDirection)

	if animationType == "Forward" then
		return "WallBoostForward"
	elseif animationType == "Left" then
		return "WallBoostLeft"
	elseif animationType == "Right" then
		return "WallBoostRight"
	else
		return "WallBoostForward" -- Fallback
	end
end

return WallBoostDirectionDetector
