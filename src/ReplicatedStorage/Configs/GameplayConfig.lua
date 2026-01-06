local GameplayConfig = {}

-- ============================================================================
-- COOLDOWNS
-- ============================================================================
GameplayConfig.Cooldowns = {
	Crouch = 0.1,  -- Delay between crouch toggles
	Jump = 0.12,   -- Delay between jumps
	Slide = 0.55,  -- Delay between slides

	WorldGravity = 196.2, -- Roblox default gravity (studs/s²)
}

-- ============================================================================
-- CHARACTER MOVEMENT & PHYSICS
-- ============================================================================
GameplayConfig.Character = {

	-- Basic movement speeds
	SprintSpeed = 28,  -- Sprinting speed
	WalkSpeed = 16,    -- Walk speed
	JumpPower = 40,    -- Standard jump velocity

	-- Sprint settings
	AutoSprint = false, -- Auto sprinting toggle (only mobile always auto-sprints)

	-- Coyote time (late jumps allowed after stepping off ledge)
	CoyoteTime = 0.12,

	-- Wall jump settings
	WallJump = {
		Enabled = true,             -- Enable/disable wall jumping
		VerticalBoost = 48,         -- Velocity added upward
		HorizontalBoost = 18,       -- Velocity added outward/forward
		WallPushForce = 28,         -- Push force away from wall

		WallDetectionDistance = 3.5, -- Raycast range to detect walls (studs)
		MinWallAngle = 55,           -- Min angle relative to vertical to count as wall
		RequireAirborne = true,      -- Must be off the ground to wall jump
		RequireSprinting = true,     -- Must be sprinting to wall jump
		ExcludeDuringSlide = true,   -- Prevent wall jump while sliding
		MaxCharges = 2,              -- Max consecutive wall jumps before landing
	},

	-- Movement physics
	MovementForce = 370,          -- Acceleration responsiveness
	FrictionMultiplier = 0.78,    -- Ground friction when not inputting movement
	AirControlMultiplier = 0.25,  -- How strong steering is while airborne
	
	AirResistance = 0.6,          -- Air drag (percentage velocity loss)
	AirborneSlideDownforce = 140, -- Down force when sliding in air

	-- Fall speed control
	FallSpeed = {
		Enabled = true,          -- Enable controlled fall limiting
		MaxFallSpeed = 25,       -- Terminal downward velocity
		DragMultiplier = 105.25, -- Fall drag strength
		AscentDrag = 0.75,       -- Drag against upward velocity

		HangTimeThreshold = 6.7, -- When upward hang begins (velocity threshold)
		HangTimeDrag = 0.3,      -- Drag applied during hang
	},

	-- Ground detection raycast
	GroundRayOffset = 0.25,
	GroundRayDistance = 0.6,

	-- Max walkable slope degrees
	MaxWalkableSlopeAngle = 48,

	-- Standing friction
	StandingFriction = {
		IdleFriction = 0.65,     -- Ground friction when idle
		MinSlopeAngle = 1,       -- Min slope to apply slope friction
		SlopeFriction = 1.1,     -- Friction applied when standing on slope
	},

	-- Crouching stats
	CrouchHeightReduction = 2,
	CrouchSpeed = 8,
	CrouchSpeedReduction = 0.5, -- Speed multiplier when crouching (0.5 = 50% speed)

	-- Directional animations (camera relative)
	DirectionalAnimations = {
		ForwardAngle = 60,
		LateralStartAngle = 60,
		LateralEndAngle = 120,
		BackwardStartAngle = 120,
		BackwardEndAngle = 240,
	},

	-- VC / bubble chat head alignment
	HeadOffset = Vector3.new(0, 2, 0),

	-- First-person part hiding
	HideFromLocalPlayer = true,
	PartsToHide = { "Body", "Feet", "Head", "Root", "CrouchBody", "CrouchHead" },
	ShowRigForTesting = true,

	-- Physical property overrides applied to character rig
	CustomPhysicalProperties = {
		Density = 0.7,
		Elasticity = 0,
		ElasticityWeight = 100,
		Friction = 0,
		FrictionWeight = 100,
	},

	-- Kill floor Y threshold
	DeathYThreshold = -100,

	-- Rig tilt and rotation for slopes
	RigRotation = {
		Enabled = true,
		MaxTiltAngle = 55, -- Max tilt degrees on slopes
		Smoothness = 38,   -- Lerp smoothing strength
		MinSlopeForRotation = 3,

		Airborne = {
			Enabled = true,
			MaxTiltAngle = 18,
			MinVerticalVelocity = 6, -- Min velocity before tilting
			Smoothness = 10,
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

		-- Automatic ragdoll triggers
		AutoRagdoll = {
			OnDeath = true, -- Ragdoll on death
			OnExplosion = false, -- Ragdoll when hit by explosions
			OnHighVelocity = false, -- Ragdoll when hit with high force
			VelocityThreshold = 100, -- Minimum velocity to trigger auto-ragdoll (studs/s)
		},

		-- Dead ragdoll cleanup
		DeadRagdoll = {
			FadeTime = 5, -- Time in seconds before dead ragdoll fades away
			FadeDuration = 0.3, -- How long the fade transition takes (instant if 0)
		},
	},
}

-- ============================================================================
-- SLIDING SYSTEM
-- ============================================================================
GameplayConfig.Sliding = {

	-- Slide physics
	InitialVelocity = 36,
	MinVelocity = 14,
	MaxVelocity = 58,
	FrictionRate = 0.92, -- Rate applied over time

	-- Slope math
	SpeedChangeRates = {
		Forward = 0.21,  -- Flat ground deceleration
		Upward = 0.7,    -- Uphill deceleration scaling
		Downward = 1.8,  -- Downhill acceleration scaling
		CrossSlope = 0.55,
	},

	SlopeThreshold = 0.02,
	SlopeSteepnessScaling = {
		Uphill = 20,
		Downhill = 12,
	},

	-- Ground checks
	GroundCheckDistance = 10,
	GroundCheckOffset = 0.5,

	WallDetection = {
		RayDistance = 2.2,
		MinWallAngle = 60,
		MaxSlidingAngle = 60,
	},

	-- Directional slide animations
	DirectionalAnimations = {
		ForwardAngle = 60,
		LateralStartAngle = 60,
		LateralEndAngle = 120,
		BackwardStartAngle = 120,
		BackwardEndAngle = 240,
	},

	-- Landing boost modifiers
	LandingBoost = {
		MinAirTime = 0.3,
		MinFallDistance = 10,
		BoostMultiplier = 0.7,
		MaxBoost = 35,
		RayDistance = 3,
		RayOffset = 0.5,
		SlopeBoostMultiplier = 1.0,
		FlatBoostMultiplier = 0.5,
		SlopeThreshold = 5,
	},

	StartMomentumPreservation = 1.5, -- Maintain speed when entering slide

	SlideBuffer = {}, -- Stores buffered slide input state

	-- Jump cancel system
	JumpCancel = {
		Enabled = true,
		JumpHeight = 35,
		MinHorizontalPower = 14,
		MaxHorizontalPower = 26,

		VelocityScaling = 0.35,
		MomentumPreservation = 0.5,
		CoyoteTime = 0.1,

		-- Boost while jumping uphill
		UphillBoost = {
			Enabled = true,
			SlopeThreshold = 0.25,
			MinVerticalBoost = 58,
			MaxVerticalBoost = 82,
			MaxSlopeAngle = 50,
			ScalingExponent = 1.2,
			HorizontalVelocityScale = 0.25,
			MinHorizontalVelocity = 5,
			MinUphillAlignment = -0.4,
		},
	},
}

return GameplayConfig
