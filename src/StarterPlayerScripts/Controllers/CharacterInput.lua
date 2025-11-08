local CharacterInput = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local Config = require(Locations.Modules.Config)
local TestMode = require(Locations.Modules.TestMode)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local MovementStateManager = require(Locations.Modules.Systems.Movement.MovementStateManager)
local SlidingSystem = require(Locations.Modules.Systems.Movement.SlidingSystem)
local CrouchUtils = require(Locations.Modules.Systems.Character.CrouchUtils)

-- Reference to main CharacterController (will be set by CharacterController:Init)
CharacterInput.CharacterController = nil

function CharacterInput:Init(characterController)
	self.CharacterController = characterController
	LogService:Info("CHARACTER", "CharacterInput initialized")
end

function CharacterInput:HandleCrouch(isCrouching)
	if not self.CharacterController.Character then
		return
	end

	if isCrouching then
		self.CharacterController.CharacterState:StopUncrouchChecking()
		-- Apply crouch state
		CrouchUtils:Crouch(self.CharacterController.Character)
		-- Transition to crouching state (visual crouch handled automatically)
		MovementStateManager:TransitionTo(MovementStateManager.States.Crouching)
	else
		-- Only start checking if visually crouched
		if CrouchUtils:IsVisuallycrouched(self.CharacterController.Character) then
			self.CharacterController.CharacterState:StartUncrouchChecking()
			return -- Don't uncrouch yet, wait for clearance
		end
		self.CharacterController.CharacterState:StopUncrouchChecking()
		-- Apply uncrouch state
		CrouchUtils:Uncrouch(self.CharacterController.Character)

		-- Check if player is still holding sprint key or has auto-sprint enabled
		local shouldRestoreSprint = self.CharacterController.IsSprinting or Config.Gameplay.Character.AutoSprint

		if shouldRestoreSprint then
			MovementStateManager:TransitionTo(MovementStateManager.States.Sprinting)
		else
			MovementStateManager:TransitionTo(MovementStateManager.States.Walking)
		end
	end
end

function CharacterInput:HandleSlideInput(isCrouching)
	if not self.CharacterController.Character then
		return
	end

	if isCrouching then
		-- Try to start slide when crouching starts
		local canSlide, reason = SlidingSystem:CanStartSlide(
			self.CharacterController.MovementInput,
			isCrouching,
			self.CharacterController.IsGrounded
		)

		if canSlide then
			-- Use cached camera angle to ensure movement direction and steering reference are synchronized
			local currentCameraAngle = math.deg(self.CharacterController.CachedCameraYAngle)

			-- Calculate movement direction based on current input and camera
			local movementDirection = self.CharacterController.CharacterMovement:CalculateMovementDirection()
			if movementDirection.Magnitude > 0 then
				SlidingSystem:StartSlide(movementDirection, currentCameraAngle)
			end
		else
			-- Debug log why slide failed
			LogService:Debug("SLIDING", "Slide attempt failed in HandleSlideInput", {
				Reason = reason,
				MovementMagnitude = self.CharacterController.MovementInput.Magnitude,
				IsGrounded = self.CharacterController.IsGrounded,
				IsCrouching = isCrouching,
				TimeSinceLastSlide = tick() - SlidingSystem.LastSlideEndTime,
				SlideEndTime = SlidingSystem.LastSlideEndTime,
				CurrentTime = tick(),
			})
		end
	else
		-- Stop slide when crouch is released - use internal state to avoid race conditions
		if SlidingSystem.IsSliding then
			-- Check clearance first before stopping slide
			if
				CrouchUtils:IsVisuallycrouched(self.CharacterController.Character)
				and not self.CharacterController.CharacterState:CanUncrouch()
			then
				-- No clearance available - stop slide but transition to crouch state and wait for clearance
				SlidingSystem:StopSlide(true, false) -- true = transition to crouch, false = don't remove visual immediately
				self.CharacterController.CharacterState:StartUncrouchChecking()
				return -- Don't uncrouch yet, wait for clearance
			else
				-- Clearance available or not visually crouched - stop slide normally
				SlidingSystem:StopSlide(false, true) -- false = transition to walking, true = remove visual immediately
				self.CharacterController.CharacterState:StopUncrouchChecking()
			end
		end
	end
end


function CharacterInput:HandleCrouchWithSlidePriority(isCrouching)
	if not self.CharacterController.Character then
		return
	end

	if isCrouching then
		local currentTime = tick()
		local timeSinceLastCrouch = currentTime - self.CharacterController.LastCrouchTime

		-- Check if player is sprinting (required for sliding)
		local isSprinting = MovementStateManager:IsSprinting()
		local hasMovementInput = self.CharacterController.MovementInput.Magnitude > 0

		-- Check cooldown status BEFORE applying new cooldown (use original time)
		local shouldApplyCooldown = timeSinceLastCrouch >= (Config.Gameplay.Cooldowns.Crouch - 0.001)
		local isCrouchCooldownActive = SlidingSystem:IsCrouchCooldownActive(self.CharacterController)

		-- Enhanced debug logging for cooldown state tracking
		if TestMode.Logging.LogSlidingSystem then
			LogService:Debug("SLIDING", "Cooldown evaluation during crouch input", {
				TimeSinceLastCrouch = string.format("%.3f", timeSinceLastCrouch),
				ShouldApplyCooldown = shouldApplyCooldown,
				IsCrouchCooldownActive = isCrouchCooldownActive,
				LastCrouchTime = string.format("%.3f", self.CharacterController.LastCrouchTime),
				CurrentTime = string.format("%.3f", currentTime),
				SlideEndTime = string.format("%.3f", SlidingSystem.LastSlideEndTime),
				IsGrounded = self.CharacterController.IsGrounded,
				IsSprinting = isSprinting,
			})
		end

		-- Apply cooldown consistently - let buffering system handle cleanup if needed
		if shouldApplyCooldown then
			self.CharacterController.LastCrouchTime = currentTime
		end

		-- Check if this is likely a "crouch after slide" vs "trying to slide"
		-- If we just had a slide very recently, treat rapid crouch as wanting to crouch, not slide again
		local timeSinceLastSlide = tick() - SlidingSystem.LastSlideEndTime
		local isLikelyTryingToCrouchAfterSlide = timeSinceLastSlide < 0.5 and timeSinceLastCrouch < 0.3

		-- Slide decision: ONLY when sprinting AND have movement input AND not trying to crouch after recent slide
		if isSprinting and hasMovementInput and not isLikelyTryingToCrouchAfterSlide then
			-- Try to start regular slide
			local canSlide, reason = SlidingSystem:CanStartSlide(
				self.CharacterController.MovementInput,
				isCrouching,
				self.CharacterController.IsGrounded
			)

			if canSlide then
				-- Regular slide is available - use it
				if TestMode.Logging.LogSlidingSystem then
					LogService:Debug("SLIDING", "Using regular slide", {
						TimeSinceLastSlide = tick() - SlidingSystem.LastSlideEndTime,
						CooldownRequired = Config.Gameplay.Cooldowns.Slide,
					})
				end
				self:HandleSlideInput(isCrouching)
				return
			else
				-- Debug log why slide failed
				LogService:Debug("SLIDING", "Slide attempt failed in HandleCrouchWithSlidePriority", {
					Reason = reason,
					MovementMagnitude = self.CharacterController.MovementInput.Magnitude,
					IsGrounded = self.CharacterController.IsGrounded,
					IsCrouching = isCrouching,
					TimeSinceLastSlide = tick() - SlidingSystem.LastSlideEndTime,
					SlideEndTime = SlidingSystem.LastSlideEndTime,
					CurrentTime = tick(),
				})
			end
		end

		-- Check for slide buffering if airborne, sprinting, and have movement input
		if not self.CharacterController.IsGrounded and isSprinting and hasMovementInput then
			-- Try to buffer regular slide
			local canBuffer, reason = SlidingSystem:CanBufferSlide(
				self.CharacterController.MovementInput,
				isCrouching,
				self.CharacterController.IsGrounded,
				self.CharacterController
			)

			if canBuffer then
				if TestMode.Logging.LogSlidingSystem then
					LogService:Debug("SLIDING", "Buffering regular slide", {
						MovementMagnitude = self.CharacterController.MovementInput.Magnitude,
						IsAirborne = not self.CharacterController.IsGrounded,
					})
				end
				local movementDirection = self.CharacterController.CharacterMovement:CalculateMovementDirection()
				if movementDirection.Magnitude > 0 then
					SlidingSystem:StartSlideBuffer(movementDirection, false) -- false = not from special case
				end
				return
			else
				LogService:Debug("CHARACTER", "Cannot buffer slide", {
					Reason = reason,
					MovementMagnitude = self.CharacterController.MovementInput.Magnitude,
					IsGrounded = self.CharacterController.IsGrounded,
					IsCrouching = isCrouching,
				})
			end
		end

		-- No slide possible - fall back to regular crouch behavior
		self:HandleCrouch(isCrouching)
	else
		-- Crouch input released - ONLY process if actually sliding or buffering
		-- This prevents race conditions where input state flickers
		if SlidingSystem.IsSliding then
			-- Check clearance first before stopping slide
			if
				CrouchUtils:IsVisuallycrouched(self.CharacterController.Character)
				and not self.CharacterController.CharacterState:CanUncrouch()
			then
				-- No clearance available - stop slide but transition to crouch state and wait for clearance
				SlidingSystem:StopSlide(true, false) -- true = transition to crouch, false = don't remove visual immediately
				self.CharacterController.CharacterState:StartUncrouchChecking()
				return -- Don't uncrouch yet, wait for clearance
			else
				-- Clearance available or not visually crouched - stop slide normally
				SlidingSystem:StopSlide(false, true) -- false = transition to walking, true = remove visual immediately
				self.CharacterController.CharacterState:StopUncrouchChecking()
			end
		elseif SlidingSystem.IsSlideBuffered then
			-- Cancel slide buffer when crouch is released
			SlidingSystem:CancelSlideBuffer("Crouch input released during buffer")
			-- Transfer slide cooldown to crouch so it still applies
			SlidingSystem:TransferSlideCooldownToCrouch(self.CharacterController)
		elseif MovementStateManager:IsCrouching() then
			-- Only handle normal crouch release if we're actually in crouch state
			-- This prevents processing spurious input releases during slides
			self:HandleCrouch(isCrouching)
		end
	end
end

return CharacterInput
