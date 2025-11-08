local CharacterState = {}

-- Services
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local CharacterLocations = require(Locations.Modules.Systems.Character.CharacterLocations)
local MovementUtils = require(Locations.Modules.Systems.Movement.MovementUtils)
local Config = require(Locations.Modules.Config)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local MovementStateManager = require(Locations.Modules.Systems.Movement.MovementStateManager)
local CrouchUtils = require(Locations.Modules.Systems.Character.CrouchUtils)
local TestMode = require(Locations.Modules.TestMode)

-- Reference to main CharacterController (will be set by CharacterController:Init)
CharacterState.CharacterController = nil

function CharacterState:Init(characterController)
	self.CharacterController = characterController
	LogService:Info("CHARACTER", "CharacterState initialized")
end

function CharacterState:IsCharacterGrounded()
	return self.CharacterController.IsGrounded
end

function CharacterState:IsCharacterCrouching()
	return self.CharacterController.IsCrouching
end

function CharacterState:IsVisuallycrouched()
	return CrouchUtils:IsVisuallycrouched(self.CharacterController.Character)
end

function CharacterState:GetCharacter()
	return self.CharacterController.Character
end

function CharacterState:GetPrimaryPart()
	return self.CharacterController.PrimaryPart
end

function CharacterState:CanUncrouch()
	if not self.CharacterController.Character then
		return false
	end

	local collisionHead = CharacterLocations:GetCollisionHead(self.CharacterController.Character)
	local collisionBody = CharacterLocations:GetCollisionBody(self.CharacterController.Character)

	if not collisionHead or not collisionBody then
		return false
	end

	-- Create OverlapParams to exclude character parts and respect actual geometry
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = { self.CharacterController.Character }
	overlapParams.RespectCanCollide = false -- Detect all parts regardless of CanCollide state
	overlapParams.MaxParts = 20 -- Reasonable limit for performance

	-- Use GetPartsInPart for accurate geometry collision detection using collision parts
	local headObstructions = workspace:GetPartsInPart(collisionHead, overlapParams)
	local bodyObstructions = workspace:GetPartsInPart(collisionBody, overlapParams)

	-- Manually filter out parts with CanCollide = false
	local function hasCollidableObstruction(parts)
		for _, part in ipairs(parts) do
			if part.CanCollide then
				return true
			end
		end
		return false
	end

	-- If any collidable parts found, there's an obstruction
	return not hasCollidableObstruction(headObstructions) and not hasCollidableObstruction(bodyObstructions)
end

function CharacterState:StartUncrouchChecking()
	self.CharacterController.WantsToUncrouch = true

	if self.CharacterController.UncrouchCheckConnection then
		self.CharacterController.UncrouchCheckConnection:Disconnect()
	end

	self.CharacterController.UncrouchCheckConnection = RunService.Heartbeat:Connect(function()
		-- Stop if conditions no longer met
		if
			not self.CharacterController.WantsToUncrouch
			or not CrouchUtils:IsVisuallycrouched(self.CharacterController.Character)
			or not self.CharacterController.Character
		then
			self:StopUncrouchChecking()
			return
		end

		-- Try to uncrouch
		if self:CanUncrouch() then
			CrouchUtils:Uncrouch(self.CharacterController.Character)

			-- Check if player is still holding sprint key or has auto-sprint enabled
			local shouldRestoreSprint = self.CharacterController.IsSprinting or Config.Gameplay.Character.AutoSprint

			if shouldRestoreSprint then
				MovementStateManager:TransitionTo(MovementStateManager.States.Sprinting)
			else
				MovementStateManager:TransitionTo(MovementStateManager.States.Walking)
			end
			-- Visual crouch removal now handled automatically by MovementStateManager
			self:StopUncrouchChecking()
		end
	end)
end

function CharacterState:StopUncrouchChecking()
	self.CharacterController.WantsToUncrouch = false
	if self.CharacterController.UncrouchCheckConnection then
		self.CharacterController.UncrouchCheckConnection:Disconnect()
		self.CharacterController.UncrouchCheckConnection = nil
	end
end

function CharacterState:HandleAutomaticCrouchAfterSlide()
	if not self.CharacterController.Character then
		return
	end

	-- Set crouch state so player can uncrouch when they release crouch key
	self.CharacterController.IsCrouching = true

	-- Ensure character crouch state is set up
	if not CrouchUtils.CharacterCrouchState[self.CharacterController.Character] then
		CrouchUtils.CharacterCrouchState[self.CharacterController.Character] = {
			IsCrouched = true,
		}
	else
		CrouchUtils.CharacterCrouchState[self.CharacterController.Character].IsCrouched = true
	end

	-- Visual crouch is now automatically handled by MovementStateManager during state transition
	-- No need to manually apply/check it here

	if TestMode.Logging.LogSlidingSystem then
		LogService:Info("CHARACTER", "Automatic crouch after slide - crouch state set up")
	end
end

function CharacterState:LogSlopeAngle()
	-- Only log every second
	local currentTime = tick()
	if currentTime - self.CharacterController.LastSlopeLogTime < 1.0 then
		return
	end
	self.CharacterController.LastSlopeLogTime = currentTime

	-- Only log if grounded and have all required components
	if
		not self.CharacterController.IsGrounded
		or not self.CharacterController.Character
		or not self.CharacterController.PrimaryPart
		or not self.CharacterController.RaycastParams
	then
		return
	end

	-- Get slope information
	local _, slopeDegrees = MovementUtils:IsSlopeWalkable(
		self.CharacterController.Character,
		self.CharacterController.PrimaryPart,
		self.CharacterController.RaycastParams
	)

	-- Only log if slope debug is enabled and slope is significant
	if Config.System.Debug.LogSlopeAngles and slopeDegrees > 1 then
		LogService:Debug("MOVEMENT", "Current slope angle", {
			SlopeDegrees = string.format("%.1f", slopeDegrees),
			CharacterPosition = self.CharacterController.PrimaryPart.Position,
			IsGrounded = self.CharacterController.IsGrounded,
		})
	end
end

return CharacterState
