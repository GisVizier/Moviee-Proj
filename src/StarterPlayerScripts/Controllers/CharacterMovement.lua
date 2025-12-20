local CharacterMovement = {}

-- Services
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local MovementUtils = require(Locations.Modules.Systems.Movement.MovementUtils)
local ValidationUtils = require(Locations.Modules.Utils.ValidationUtils)
local Config = require(Locations.Modules.Config)
local ConfigCache = require(Locations.Modules.Systems.Core.ConfigCache)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local MovementStateManager = require(Locations.Modules.Systems.Movement.MovementStateManager)
local SlidingSystem = require(Locations.Modules.Systems.Movement.SlidingSystem)
local WallJumpUtils = require(Locations.Modules.Systems.Movement.WallJumpUtils)
local TestMode = require(Locations.Modules.TestMode)
local RemoteEvents = require(Locations.Modules.RemoteEvents)

-- Performance optimizations
local math_rad = math.rad
local vector3_new = Vector3.new

-- Reference to main CharacterController (will be set by CharacterController:Init)
CharacterMovement.CharacterController = nil

function CharacterMovement:Init(characterController)
	self.CharacterController = characterController
	LogService:Info("CHARACTER", "CharacterMovement initialized")
end

function CharacterMovement:StartMovementLoop()
	LogService:Debug("CHARACTER", "StartMovementLoop called", {
		HasExistingConnection = self.CharacterController.Connection ~= nil,
		CallStack = debug.traceback("", 2),
	})

	if self.CharacterController.Connection then
		LogService:Debug("CHARACTER", "Disconnecting existing movement loop")
		self.CharacterController.Connection:Disconnect()
	end

	self.CharacterController.Connection = RunService.Heartbeat:Connect(function()
		local currentTime = tick()
		local deltaTime = currentTime - self.CharacterController.LastUpdateTime

		-- Limit update frequency for performance
		if deltaTime >= self.CharacterController.MinFrameTime then
			self.CharacterController.LastUpdateTime = currentTime
			self:UpdateMovement(deltaTime)
		end
	end)

	LogService:Debug("CHARACTER", "Movement loop started successfully")
end

function CharacterMovement:UpdateMovement(_deltaTime)
	if
		not ValidationUtils:IsPrimaryPartValid(self.CharacterController.PrimaryPart)
		or not self.CharacterController.VectorForce
	then
		return
	end

	-- Check for death (falling off map) - CLIENT-SIDE detection
	self:CheckDeath()

	-- Update cached camera rotation once per frame for performance
	self:UpdateCachedCameraRotation()

	-- Cancel jump velocity while buffered slide is active (before checking grounded)
	if SlidingSystem.IsSlideBuffered and not self.CharacterController.IsGrounded then
		local primaryPart = self.CharacterController.PrimaryPart
		if primaryPart then
			local currentVelocity = primaryPart.AssemblyLinearVelocity
			if currentVelocity.Y > 0 then
				-- Cancel upward velocity while buffering, preserve horizontal
				primaryPart.AssemblyLinearVelocity = Vector3.new(
					currentVelocity.X,
					math.min(currentVelocity.Y * 0.5, 0), -- Rapidly reduce upward velocity
					currentVelocity.Z
				)
			end
		end
	end

	self:CheckGrounded()

	-- Log slope angle every second
	self.CharacterController.CharacterState:LogSlopeAngle()

	-- Check for buffered slide landing
	if SlidingSystem.IsSlideBuffered and self.CharacterController.IsGrounded then
		-- Apply strong downward force when landing with buffered slide
		local primaryPart = self.CharacterController.PrimaryPart
		if primaryPart then
			local currentVelocity = primaryPart.AssemblyLinearVelocity
			-- Apply strong downward velocity to immediately ground the character
			primaryPart.AssemblyLinearVelocity = Vector3.new(
				currentVelocity.X,
				-50, -- Strong downward velocity to immediately ground the character
				currentVelocity.Z
			)
			if TestMode.Logging.LogSlidingSystem then
				LogService:Debug("SLIDING", "Applied grounding force on buffered landing", {
					OriginalY = currentVelocity.Y,
					NewY = -50,
				})
			end
		end

		-- Player has landed with a buffered slide - execute it with current direction
		local currentDirection = self:CalculateMovementDirection()
		local currentCameraAngle = math.deg(self.CharacterController.CachedCameraYAngle)

		if TestMode.Logging.LogSlidingSystem then
			LogService:Info("CHARACTER", "SLIDE BUFFER LANDING DETECTED", {
				BufferDuration = tick() - SlidingSystem.SlideBufferStartTime,
				HasMovementInput = currentDirection.Magnitude > 0,
				MovementMagnitude = currentDirection.Magnitude,
				LandingPosition = self.CharacterController.PrimaryPart.Position.Y,
			})
		end

		if currentDirection.Magnitude > 0 then
			if TestMode.Logging.LogSlidingSystem then
				LogService:Info("SLIDING", "SLIDE BUFFER EXECUTED SUCCESSFULLY", {
					BufferDuration = tick() - SlidingSystem.SlideBufferStartTime,
					ExecutionTrigger = "Player landed with movement input",
					MovementMagnitude = currentDirection.Magnitude,
				})
			end
			SlidingSystem:StartSlide(currentDirection, currentCameraAngle)
		else
			-- No movement input at landing - cancel the buffer
			if TestMode.Logging.LogSlidingSystem then
				LogService:Info("CHARACTER", "Cancelling slide buffer - no movement input")
			end
			SlidingSystem:CancelSlideBuffer("No movement input at landing")
		end
	end

	-- Check for buffered jump cancel landing
	if SlidingSystem.IsJumpCancelBuffered and self.CharacterController.IsGrounded then
		-- Player has landed with a buffered jump cancel - execute it
		local bufferedDirection = SlidingSystem.BufferedJumpCancelDirection
		SlidingSystem:ExecuteJumpCancel(bufferedDirection, self.CharacterController)
		SlidingSystem:CancelJumpCancelBuffer()
	end

	-- Update rotation and apply movement based on state
	if not MovementStateManager:IsSliding() then
		self:UpdateRotation()
		self:ApplyMovement()
	end
	-- While sliding, skip rotation and movement - SlidingPhysics handles both

	-- Update autojump state (detects landings for mobile autojump)
	if self.CharacterController.MovementInputProcessor then
		self.CharacterController.MovementInputProcessor:UpdateAutoJump()
	end

	-- Let movement input processor handle any pending jump inputs based on current state
	if
		self.CharacterController.MovementInputProcessor
		and self.CharacterController.MovementInputProcessor:ShouldProcessJump()
	then
		self.CharacterController.MovementInputProcessor:ProcessJumpInput()
	end
end

function CharacterMovement:UpdateCachedCameraRotation()
	if not self.CharacterController.CameraController then
		return
	end

	local cameraAngles = self.CharacterController.CameraController:GetCameraAngles()

	-- During sliding, use tiny threshold for precision; otherwise update on any camera change
	local threshold = MovementStateManager:IsSliding() and 0.01 or 0

	-- Only update if camera angles have changed
	if
		not self.CharacterController.LastCameraAngles
		or math.abs(self.CharacterController.LastCameraAngles.X - cameraAngles.X) > threshold
	then
		self.CharacterController.CachedCameraYAngle = math_rad(cameraAngles.X)
		self.CharacterController.LastCameraAngles = cameraAngles
		self.CharacterController.CameraRotationChanged = true -- Flag that rotation needs updating
	else
		self.CharacterController.CameraRotationChanged = false
	end
end

function CharacterMovement:UpdateRotation()
	if not self.CharacterController.CameraController then
		return
	end

	-- Only update rotation when camera angle has actually changed
	-- This allows AlignOrientation to smoothly interpolate instead of being forced every frame
	if self.CharacterController.CameraRotationChanged then
		MovementUtils:SetCharacterRotation(
			self.CharacterController.AlignOrientation,
			self.CharacterController.CachedCameraYAngle
		)
	end
end

function CharacterMovement:IsInCoyoteTime()
	if self.CharacterController.IsGrounded then
		return true -- Always allow jumping when grounded
	end

	local currentTime = tick()
	local timeSinceGrounded = currentTime - self.CharacterController.LastGroundedTime
	return timeSinceGrounded <= Config.Gameplay.Character.CoyoteTime
end

function CharacterMovement:CheckGrounded()
	if
		not self.CharacterController.Character
		or not self.CharacterController.PrimaryPart
		or not self.CharacterController.RaycastParams
	then
		self.CharacterController.IsGrounded = false
		return
	end

	self.CharacterController.WasGrounded = self.CharacterController.IsGrounded
	self.CharacterController.IsGrounded = MovementUtils:CheckGrounded(
		self.CharacterController.Character,
		self.CharacterController.PrimaryPart,
		self.CharacterController.RaycastParams
	)

	-- Update grounded state in MovementStateManager for animations and other systems
	MovementStateManager:UpdateGroundedState(self.CharacterController.IsGrounded)

	-- Update coyote time tracking
	if self.CharacterController.IsGrounded then
		self.CharacterController.LastGroundedTime = tick()

		-- Reset wall jump charges when landing
		WallJumpUtils:ResetCharges()
	end

	-- Detect landing after jump for slide buffering (only if we have a recorded jump)
	local lastJumpTime = self.CharacterController.MovementInputProcessor
			and self.CharacterController.MovementInputProcessor.LastJumpTime
		or 0
	if not self.CharacterController.WasGrounded and self.CharacterController.IsGrounded and lastJumpTime > 0 then
		-- Player just landed after a recorded jump
		local timeSinceJump = tick() - lastJumpTime
		-- Only log if within reasonable time window (prevent old jump times)
		if timeSinceJump < 10 then -- 10 second max for any jump-land detection
			LogService:Debug("CHARACTER", "Landing detected after recorded jump", {
				TimeSinceJump = timeSinceJump,
			})
		end

	end

	if
		Config.System.Debug.LogGroundDetection
		and self.CharacterController.WasGrounded ~= self.CharacterController.IsGrounded
	then
		LogService:Debug("GROUND", "Ground state changed", {
			IsGrounded = self.CharacterController.IsGrounded,
			WasGrounded = self.CharacterController.WasGrounded,
		})
	end
end

function CharacterMovement:ApplyMovement()
	local moveVector = self:CalculateMovement()
	local currentVelocity = self.CharacterController.PrimaryPart.AssemblyLinearVelocity

	-- Determine if player is trying to move (has movement input)
	local isMoving = self.CharacterController.MovementInput.Magnitude > 0

	-- Update standing friction based on movement state and slope
	MovementUtils:UpdateStandingFriction(
		self.CharacterController.Character,
		self.CharacterController.PrimaryPart,
		self.CharacterController.RaycastParams,
		isMoving
	)

	-- Calculate target speed based on movement state
	local targetSpeed = nil -- nil = use default WALK_SPEED
	if MovementStateManager:IsSprinting() then
		-- Sprint uses sprint speed
		targetSpeed = Config.Gameplay.Character.SprintSpeed
	elseif MovementStateManager:IsCrouching() then
		-- Crouch walking uses crouch speed
		targetSpeed = Config.Gameplay.Character.CrouchSpeed
	end
	-- Walking state uses default (WalkSpeed)

	local moveForce = MovementUtils:CalculateMovementForce(
		moveVector,
		currentVelocity,
		self.CharacterController.IsGrounded,
		self.CharacterController.Character,
		self.CharacterController.PrimaryPart,
		self.CharacterController.RaycastParams,
		targetSpeed
	)

	-- Apply air resistance when falling (slower fall speed)
	local verticalForce = 0
	if ConfigCache.FALL_SPEED_ENABLED and not self.CharacterController.IsGrounded then
		local currentYVelocity = currentVelocity.Y
		local absYVelocity = math.abs(currentYVelocity)
		local mass = self.CharacterController.PrimaryPart.AssemblyMass

		if currentYVelocity > 0 then
			local ascentDrag = ConfigCache.ASCENT_DRAG or 0.012
			verticalForce = -currentYVelocity * ascentDrag * mass

		elseif absYVelocity < ConfigCache.HANG_TIME_THRESHOLD then
			local hangDrag = ConfigCache.HANG_TIME_DRAG or 0.08
			local hangForce = ConfigCache.WORLD_GRAVITY * mass * hangDrag
			verticalForce = hangForce

		elseif currentYVelocity < 0 then
			local maxFallSpeed = ConfigCache.MAX_FALL_SPEED

			if absYVelocity > maxFallSpeed then
				local terminalForce = ConfigCache.WORLD_GRAVITY * mass
				local damping = (absYVelocity - maxFallSpeed) * ConfigCache.FALL_DRAG_MULTIPLIER * mass
				verticalForce = terminalForce + damping
			else
				local fallProgress = absYVelocity / maxFallSpeed
				local drag = fallProgress * ConfigCache.FALL_DRAG_MULTIPLIER * mass * 0.5
				verticalForce = drag
			end
		end
	end
	
	local finalForce = vector3_new(moveForce.X, verticalForce, moveForce.Z)

	self.CharacterController.VectorForce.Force = finalForce
end

function CharacterMovement:CalculateMovement()
	if not self.CharacterController.CameraController then
		return vector3_new(0, 0, 0)
	end

	return MovementUtils:CalculateWorldMovementDirection(
		self.CharacterController.MovementInput,
		self.CharacterController.CachedCameraYAngle,
		true
	)
end

function CharacterMovement:CalculateMovementDirection()
	return self:CalculateMovement()
end

function CharacterMovement:CheckDeath()
	-- Check if character has fallen below death threshold
	local currentPosition = self.CharacterController.PrimaryPart.Position
	local deathThreshold = Config.Gameplay.Character.DeathYThreshold

	if currentPosition.Y < deathThreshold then
		LogService:Info("CHARACTER", "Death detected (fell off map)", {
			Position = currentPosition,
			Threshold = deathThreshold,
		})

		-- Get player's Humanoid and kill them (Humanoid.Died event will handle respawn)
		local player = game.Players.LocalPlayer
		if player and player.Character then
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				humanoid.Health = 0 -- Kill player (triggers Humanoid.Died on server)
			end
		end

		-- Disable movement loop to prevent further updates until respawn
		if self.CharacterController.Connection then
			self.CharacterController.Connection:Disconnect()
			self.CharacterController.Connection = nil
		end
	end
end

return CharacterMovement
