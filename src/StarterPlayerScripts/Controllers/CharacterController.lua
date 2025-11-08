local CharacterController = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)

-- Character Controller modules
local CharacterSetup = require(Locations.Client.Controllers.CharacterSetup)
local CharacterMovement = require(Locations.Client.Controllers.CharacterMovement)
local CharacterInput = require(Locations.Client.Controllers.CharacterInput)
local CharacterState = require(Locations.Client.Controllers.CharacterState)

-- Performance optimizations
local vector2_new = Vector2.new

CharacterController.Character = nil
CharacterController.PrimaryPart = nil
CharacterController.IsGrounded = false

-- Performance tracking
CharacterController.LastUpdateTime = 0
CharacterController.MinFrameTime = 0 -- No frame limit - update every Heartbeat for smooth high-refresh-rate displays
CharacterController.WasGrounded = false
CharacterController.Connection = nil

-- Coyote time tracking
CharacterController.LastGroundedTime = 0

CharacterController.MovementInput = vector2_new(0, 0)
CharacterController.IsSprinting = false
CharacterController.IsCrouching = false
CharacterController.WantsToUncrouch = false
CharacterController.UncrouchCheckConnection = nil

-- Cooldown tracking
CharacterController.LastCrouchTime = 0 -- Will be initialized in Init()

-- Movement input processor (handles state-aware input)
CharacterController.MovementInputProcessor = nil

-- Slope angle logging
CharacterController.LastSlopeLogTime = 0

CharacterController.InputManager = nil
CharacterController.CameraController = nil

-- Track input connections to prevent duplicates
CharacterController.InputsConnected = false
CharacterController.ConnectionCount = 0

-- Performance optimization: cache camera rotation
CharacterController.CachedCameraYAngle = 0
CharacterController.LastCameraAngles = nil

CharacterController.VectorForce = nil
CharacterController.AlignOrientation = nil
CharacterController.Attachment0 = nil
CharacterController.Attachment1 = nil
CharacterController.RaycastParams = nil
CharacterController.FeetPart = nil

function CharacterController:Init()
	-- Initialize all module components
	self.CharacterSetup = CharacterSetup
	self.CharacterMovement = CharacterMovement
	self.CharacterInput = CharacterInput
	self.CharacterState = CharacterState

	-- Initialize each module with reference to this controller
	self.CharacterSetup:Init(self)
	self.CharacterMovement:Init(self)
	self.CharacterInput:Init(self)
	self.CharacterState:Init(self)

	-- Delegate to CharacterSetup for initialization
	self.CharacterSetup:InitializeController()
end

function CharacterController:ConnectToInputs(inputManager, cameraController)
	-- Delegate to CharacterSetup
	self.CharacterSetup:ConnectToInputs(inputManager, cameraController)
end

function CharacterController:OnCharacterSpawned(character)
	-- Delegate to CharacterSetup
	self.CharacterSetup:OnCharacterSpawned(character)
end

function CharacterController:SetupCharacterComponents()
	-- Delegate to CharacterSetup
	self.CharacterSetup:SetupCharacterComponents()
end

function CharacterController:OnCharacterRemoving(character)
	-- Delegate to CharacterSetup
	self.CharacterSetup:OnCharacterRemoving(character)
end

function CharacterController:SetupModernPhysics()
	-- Delegate to CharacterSetup
	self.CharacterSetup:SetupModernPhysics()
end

function CharacterController:SetupRaycast()
	-- Delegate to CharacterSetup
	self.CharacterSetup:SetupRaycast()
end

function CharacterController:CleanupCharacter()
	-- Delegate to CharacterSetup
	self.CharacterSetup:CleanupCharacter()
end

function CharacterController:StartMovementLoop()
	-- Delegate to CharacterMovement
	self.CharacterMovement:StartMovementLoop()
end

function CharacterController:UpdateMovement(_deltaTime)
	-- Delegate to CharacterMovement
	self.CharacterMovement:UpdateMovement(_deltaTime)
end

function CharacterController:UpdateCachedCameraRotation()
	-- Delegate to CharacterMovement
	self.CharacterMovement:UpdateCachedCameraRotation()
end

function CharacterController:UpdateRotation()
	-- Delegate to CharacterMovement
	self.CharacterMovement:UpdateRotation()
end

function CharacterController:IsInCoyoteTime()
	-- Delegate to CharacterMovement
	return self.CharacterMovement:IsInCoyoteTime()
end

function CharacterController:CheckGrounded()
	-- Delegate to CharacterMovement
	self.CharacterMovement:CheckGrounded()
end

function CharacterController:ApplyMovement()
	-- Delegate to CharacterMovement
	self.CharacterMovement:ApplyMovement()
end

function CharacterController:CalculateMovement()
	-- Delegate to CharacterMovement
	return self.CharacterMovement:CalculateMovement()
end

function CharacterController:ConfigureCharacterParts()
	-- Delegate to CharacterSetup
	self.CharacterSetup:ConfigureCharacterParts()
end

function CharacterController:HideCharacterParts()
	-- Delegate to CharacterSetup
	self.CharacterSetup:HideCharacterParts()
end

function CharacterController:GetCharacter()
	-- Delegate to CharacterState
	return self.CharacterState:GetCharacter()
end

function CharacterController:GetPrimaryPart()
	-- Delegate to CharacterState
	return self.CharacterState:GetPrimaryPart()
end

function CharacterController:IsCharacterGrounded()
	-- Delegate to CharacterState
	return self.CharacterState:IsCharacterGrounded()
end

function CharacterController:HandleCrouch(isCrouching)
	-- Delegate to CharacterInput
	self.CharacterInput:HandleCrouch(isCrouching)
end

function CharacterController:IsCharacterCrouching()
	-- Delegate to CharacterState
	return self.CharacterState:IsCharacterCrouching()
end

function CharacterController:HandleSlideInput(isCrouching)
	-- Delegate to CharacterInput
	self.CharacterInput:HandleSlideInput(isCrouching)
end

function CharacterController:HandleCrouchWithSlidePriority(isCrouching)
	-- Delegate to CharacterInput
	self.CharacterInput:HandleCrouchWithSlidePriority(isCrouching)
end

function CharacterController:CalculateMovementDirection()
	-- Delegate to CharacterMovement
	return self.CharacterMovement:CalculateMovementDirection()
end

function CharacterController:IsVisuallycrouched()
	-- Delegate to CharacterState
	return self.CharacterState:IsVisuallycrouched()
end

function CharacterController:CanUncrouch()
	-- Delegate to CharacterState
	return self.CharacterState:CanUncrouch()
end

function CharacterController:StartUncrouchChecking()
	-- Delegate to CharacterState
	self.CharacterState:StartUncrouchChecking()
end

function CharacterController:StopUncrouchChecking()
	-- Delegate to CharacterState
	self.CharacterState:StopUncrouchChecking()
end

function CharacterController:HandleAutomaticCrouchAfterSlide()
	-- Delegate to CharacterState
	self.CharacterState:HandleAutomaticCrouchAfterSlide()
end

function CharacterController:LogSlopeAngle()
	-- Delegate to CharacterState
	self.CharacterState:LogSlopeAngle()
end

return CharacterController
