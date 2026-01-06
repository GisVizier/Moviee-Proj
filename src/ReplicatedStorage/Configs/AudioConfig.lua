local AudioConfig = {}

-- =============================================================================
-- SOUND IDS & ASSETS
-- =============================================================================

-- All sound asset IDs stored in one place for easy management
AudioConfig.SoundIds = {
	JumpPad = "rbxassetid://5356058949",
	LadderClimb = "rbxassetid://7131666931",
	LandingBoost = "rbxassetid://9120885468",
	-- Add more sound IDs here as needed
	-- Footstep = "rbxassetid://123456789",
	-- Jump = "rbxassetid://987654321",
}

-- =============================================================================
-- SOUNDGROUP SETTINGS
-- =============================================================================

AudioConfig.Groups = {
	Music = {
		Volume = 0.7,
		Effects = {},
	},
	SFX = {
		Volume = 0.8,
		Effects = {},
	},
	Movement = {
		Volume = 0.6,
		Effects = {},
	},
	Voice = {
		Volume = 1.0,
		Effects = {},
	},
	UI = {
		Volume = 0.5,
		Effects = {},
	},
}

-- =============================================================================
-- SOUND DEFINITIONS
-- =============================================================================

AudioConfig.Sounds = {
	Movement = {
		-- Jump pad sound
		JumpPad = {
			Id = AudioConfig.SoundIds.JumpPad,
			Volume = 0.6,
			Pitch = 1.2,
			EmitterSize = 20,
			MinDistance = 10,
			MaxDistance = 60,
			RollOffMode = Enum.RollOffMode.Linear,
			Effects = {},
		},
		-- Ladder climbing sound
		LadderClimb = {
			Id = AudioConfig.SoundIds.LadderClimb,
			Volume = 0.4,
			Pitch = 1.0,
			EmitterSize = 15,
			MinDistance = 8,
			MaxDistance = 40,
			RollOffMode = Enum.RollOffMode.Linear,
			Looped = true, -- Should loop while climbing
			Effects = {},
		},
		-- Landing boost sound
		LandingBoost = {
			Id = AudioConfig.SoundIds.LandingBoost,
			Volume = 0.5,
			Pitch = 1.0,
			EmitterSize = 20,
			MinDistance = 10,
			MaxDistance = 50,
			RollOffMode = Enum.RollOffMode.Linear,
			Effects = {},
		},
	},
}

-- =============================================================================
-- MASTER VOLUME SETTINGS
-- =============================================================================

AudioConfig.MasterVolume = 1.0

-- =============================================================================
-- PERFORMANCE SETTINGS
-- =============================================================================

AudioConfig.Performance = {
	-- Sound pool initial size per sound type
	InitialPoolSize = 3,
	-- Maximum sounds playing simultaneously per category
	MaxConcurrentSounds = {
		Movement = 8,
		SFX = 12,
		Music = 2,
		Voice = 4,
		UI = 6,
	},
	-- Distance culling - don't replicate sounds beyond this distance
	MaxReplicationDistance = 150,
	-- Rate limiting - max sound requests per player per second
	MaxSoundRequestsPerSecond = 10,
}

-- =============================================================================
-- REPLICATION SETTINGS
-- =============================================================================

AudioConfig.Replication = {
	-- Categories that should be replicated to other players
	ReplicatedCategories = {
		Movement = true,
		SFX = false, -- Most SFX are local-only
		Music = false, -- Music is typically synchronized differently
		Voice = true,
		UI = false, -- UI sounds are always local
	},
	-- Validation settings
	ValidatePlayerDistance = true, -- Check if player is in range before replicating
	RequireLineOfSight = false, -- Don't require line of sight for sound replication
}

return AudioConfig
