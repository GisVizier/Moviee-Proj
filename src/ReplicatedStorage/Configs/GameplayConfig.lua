local GameplayConfig = {}

-- =============================================================================
-- COOLDOWNS
-- =============================================================================

GameplayConfig.Cooldowns = {
	Crouch = 0.15,
	Jump = 0.25,
	Slide = 0.85,
}

-- =============================================================================
-- CHARACTER MOVEMENT & PHYSICS
-- =============================================================================

GameplayConfig.Character = {
	-- Basic movement speeds
	SprintSpeed = 28, -- Sprint speed (current walk speed)
	WalkSpeed = 15, -- Walk speed (75% of sprint, between crouch and sprint)
	JumpPower = 40.7,

	-- Sprint settings
	AutoSprint = false, -- Auto-sprint when moving (PC/Controller). Mobile always auto-sprints.

	-- Coyote time (grace period for jumping after leaving ground)
	CoyoteTime = 0.35, -- Seconds player can jump after leaving ground

	-- Wall jump settings
	WallJump = {
		Enabled = true, -- Enable/disable wall jumping
		VerticalBoost = 40.95, -- Vertical velocity applied on wall jump (studs/s)
		HorizontalBoost = 15, -- Horizontal velocity in camera direction (studs/s)
		WallPushForce = 40, -- How much to push away from the wall (studs/s)

		WallDetectionDistance = 5, -- How far to raycast for walls (studs) - increased for better detection
		MinWallAngle = 60, -- Minimum degrees from vertical to be considered a wall - lowered to allow more surfaces
		RequireAirborne = true, -- Require player to be airborne (not grounded)
		RequireSprinting = true, -- Require player to be sprinting to wall jump
		ExcludeDuringSlide = true, -- Prevent wall jumping during slide state
		MaxCharges = 3, -- Number of wall jumps allowed before landing resets charges
	},

	-- Movement physics
	MovementForce = 455.7, -- How fast character accelerates - higher = more responsive
	FrictionMultiplier = 0.67, -- How fast momentum decays when no input (lower = more momentum retention)
	AirControlMultiplier = 0.085,
	
	AirResistance = 0.75, -- Proportional air resistance for sliding when airborne (percentage velocity loss per second)
	AirborneSlideDownforce = 225, -- Constant downward force applied when airborne during slide (studs/s²)

	-- Fall speed control (air resistance when falling)
	FallSpeed = {
		Enabled = true, -- Enable/disable slower falling
		MaxFallSpeed = 1.08, -- Maximum falling speed (studs/s) - Roblox gravity is ~196.2 studs/s²
		DragMultiplier = 0.015, -- Air resistance strength (higher = more drag, slower falling)
	},

	-- Ground detection raycast settings - tweak if characters float or sink
	GroundRayOffset = 0.25,
	GroundRayDistance = 0.65,

	-- Slope restrictions
	MaxWalkableSlopeAngle = 45, -- Maximum slope angle in degrees that can be walked on

	-- Standing friction (prevents sliding when idle)
	StandingFriction = {
		IdleFriction = 0.5, -- Friction applied when standing still on flat ground
		MinSlopeAngle = 1, -- Minimum slope angle (degrees) to apply slope friction
		SlopeFriction = 1, -- Friction applied to character parts when standing on a slope
	},

	-- Crouch settings
	CrouchHeightReduction = 2,
	CrouchSpeed = 6.7, -- Crouch speed (50% of WalkSpeed)

	-- Directional walk/sprint/crouch animation zones (in degrees from camera direction)
	DirectionalAnimations = {
		ForwardAngle = 60, -- 0° to 60°: Forward walk/crouch
		LateralStartAngle = 60, -- 60° to 120°: Right lateral walk/crouch
		LateralEndAngle = 120,
		BackwardStartAngle = 120, -- 120° to 240°: Backward walk/crouch
		BackwardEndAngle = 240,
		-- 240° to 300°: Left lateral walk/crouch (mirrors right)
		-- 300° to 360°: Forward walk/crouch (wraps around)
	},

	-- Voice chat / Bubble chat humanoid positioning
	HeadOffset = Vector3.new(0, 2, 0), -- Offset for minimal Head part from Root

	-- Visibility settings
	HideFromLocalPlayer = true,
	PartsToHide = { "Body", "Feet", "Head", "Root", "CrouchBody", "CrouchHead" },
	ShowRigForTesting = true, -- Set to true to show ONLY limbs (arms, legs) for testing animations. Head and torso stay hidden.

	-- Physics properties applied to all character parts
	CustomPhysicalProperties = {
		Density = 0.7,
		Elasticity = 0,
		ElasticityWeight = 100,
		Friction = 0,
		FrictionWeight = 100,
	},

	-- Death detection
	DeathYThreshold = -100, -- Y position below which character dies (falling off map)

	-- Rig rotation on slopes (visual tilt during slides)
	RigRotation = {
		Enabled = true, -- Enable/disable rig rotation on slopes
		MaxTiltAngle = 60, -- Maximum degrees to tilt the rig forward/backward
		Smoothness = 45, -- Higher = smoother transitions (lerp alpha multiplier)
		MinSlopeForRotation = 3, -- Minimum slope angle (degrees) to start rotating rig

		-- Airborne rotation (when not grounded during slides)
		Airborne = {
			Enabled = true, -- Enable/disable airborne tilt
			MaxTiltAngle = 20, -- Maximum tilt when ascending/descending
			MinVerticalVelocity = 5, -- Minimum Y velocity (studs/s) to start tilting
			Smoothness = 12, -- Airborne rotation smoothness (slightly snappier than grounded)
		},
	},

	-- Ragdoll system (visual R6 rig physics)
	Ragdoll = {
		-- Physics properties
		Physics = {
			Density = 0.7, -- Limb physics density
			Friction = 0.5, -- Surface friction for ragdoll parts
			Elasticity = 0, -- Bounciness (0 = no bounce)
			HeadDensity = 0.7, -- Head uses lighter physics for more natural movement
			HeadFriction = 0.3, -- Lower friction for head to reduce stiffness
		},

		-- Joint angle limits (in degrees)
		JointLimits = {
			Neck = {
				UpperAngle = 45, -- Max cone angle for head rotation
				TwistLowerAngle = -60, -- Left/right twist limits
				TwistUpperAngle = 60,
				MaxFrictionTorque = 10, -- Resistance to rotation (higher = stiffer neck)
			},
			Shoulder = {
				UpperAngle = 90,
				TwistLowerAngle = -75,
				TwistUpperAngle = 75,
				MaxFrictionTorque = 5,
			},
			Hip = {
				UpperAngle = 90,
				TwistLowerAngle = -45,
				TwistUpperAngle = 45,
				MaxFrictionTorque = 5,
			},
			RootJoint = {
				UpperAngle = 30,
				TwistLowerAngle = -45,
				TwistUpperAngle = 45,
				MaxFrictionTorque = 15, -- Stiffer spine
			},
		},

		-- Automatic ragdoll triggers (for future implementation)
		AutoRagdoll = {
			OnDeath = false, -- Ragdoll on death (set to true when ready)
			OnExplosion = false, -- Ragdoll when hit by explosions
			OnHighVelocity = false, -- Ragdoll when hit with high force
			VelocityThreshold = 100, -- Minimum velocity to trigger auto-ragdoll (studs/s)
		},
	},
}

-- =============================================================================
-- SLIDING SYSTEM
-- =============================================================================

GameplayConfig.Sliding = {
	-- Slide physics
	InitialVelocity = 45, -- Starting speed (increased from 40 for more impactful slide start)
	MinVelocity = 20, -- Stop when this slow
	MaxVelocity = 75, -- Max speed (reduced from 125)
	FrictionRate = 0.815, -- Friction (multiplier reduction per second, increased from 0.6 for faster slowdown)

	-- Slope physics
	SpeedChangeRates = {
		Forward = 0.45, -- Flat ground deceleration (increased from 0.3 for faster slowdown on flat)
		Upward = 0.5, -- Going uphill (scaled by slope steepness)
		Downward = 2.5, -- Going downhill acceleration (increased from 1.8 for faster downhill gain)
		CrossSlope = 0.45, -- Going across slope
	},

	SlopeThreshold = 0.02, -- Minimum angle to detect as slope
	SlopeSteepnessScaling = {
		Uphill = 25, -- Uphill steepness scaling (lower = more aggressive)
		Downhill = 7.5, -- Downhill steepness scaling (reduced from 20 for more aggressive downhill acceleration)
	},

	-- Ground & wall detection
	GroundCheckDistance = 10, -- Raycast distance for ground detection
	GroundCheckOffset = 0.5, -- Raycast offset from character position
	WallDetection = {
		RayDistance = 2, -- How far ahead in slide direction to detect walls
		MinWallAngle = 65, -- Minimum degrees from vertical to consider a wall
		MaxSlidingAngle = 70, -- Maximum angle away from wall you can slide (0-90°, LOWER = stricter, HIGHER = more lenient)
	},

	-- Directional slide animation zones (in degrees from camera direction)
	DirectionalAnimations = {
		ForwardAngle = 60, -- 0° to 60°: Forward slide
		LateralStartAngle = 60, -- 60° to 120°: Right lateral slide
		LateralEndAngle = 120,
		BackwardStartAngle = 120, -- 120° to 240°: Backward slide (face camera)
		BackwardEndAngle = 240,
		-- 240° to 300°: Left lateral slide (mirrors right)
		-- 300° to 360°: Forward slide (wraps around)
	},

	-- Landing boost
	LandingBoost = {
		MinAirTime = 0.4, -- Minimum seconds airborne to get boost
		MinFallDistance = 15, -- Minimum studs fallen to get boost
		BoostMultiplier = 1.01, -- Velocity boost = fall_distance * this (reduced from 0.65)
		MaxBoost = 50, -- Maximum boost velocity (reduced from 100)
		RayDistance = 3, -- Ray distance for landing detection
		RayOffset = 0.5, -- Ray offset from character position
		SlopeBoostMultiplier = 1.0, -- Full boost when landing on slopes
		FlatBoostMultiplier = 0.75, -- Reduced boost when landing on flat ground
		SlopeThreshold = 5, -- Minimum slope angle in degrees to count as "slope" vs "flat"
	},

	-- Momentum preservation when starting a slide
	StartMomentumPreservation = 0.45, -- How much existing horizontal momentum to preserve when entering slide (reduced from 0.2 for slower starts)

	-- Slide buffering (allows buffering slide input during jump)
	SlideBuffer = {
		-- Immediate buffering with efficient cooldown bypass system
	},

	-- Jump cancel system
	JumpCancel = {
		Enabled = true,
		JumpHeight = 40.95, -- Jump power when canceling slide (matches normal jump)
		MinHorizontalPower = 25.7, -- Minimum horizontal power (when sliding slowly)
		MaxHorizontalPower = 45.7, -- Maximum horizontal power (reduced from 120 for less aggressive jumps)

		VelocityScaling = 0.005, -- Multiplier for current slide velocity (reduced from 0.75)
		MomentumPreservation = 0.5, -- How much existing horizontal momentum to preserve (reduced from 0.4)
		CoyoteTime = 0.135, -- Grace period after slide stops to still allow jump cancel

		-- Uphill boost settings (activates when jump canceling while sliding uphill)
		UphillBoost = {
			Enabled = true,
			SlopeThreshold = 0.45, -- Match sliding system's slope detection (same as line 133)
			MinVerticalBoost = 40.7, -- Vertical boost on gentle uphill slopes (~5-15 degrees)
			MaxVerticalBoost = 60, -- Vertical boost on steep ramps (~30-45 degrees)
			MaxSlopeAngle = 60, -- Maximum slope angle for boost calculation (matches MaxWalkableSlopeAngle)

			ScalingExponent = 2, -- Curve shape: 1 = linear, 2 = quadratic (less boost on gentle slopes), 3 = cubic (even less)
			HorizontalVelocityScale = 0.4, -- Percentage of current slide velocity to preserve (80%)
			MinHorizontalVelocity = 5, -- Minimum horizontal boost velocity (studs/s)
			MinUphillAlignment = -0.7, -- Minimum alignment with uphill direction to get boost (-1 = directly uphill, 0 = perpendicular, 1 = downhill)
		},
	},
}

return GameplayConfig
