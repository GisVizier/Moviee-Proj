local HealthConfig = {}

-- =============================================================================
-- PLAYER HEALTH
-- =============================================================================

HealthConfig.Player = {
	MaxHealth = 150, -- Maximum player health
	StartHealth = 150, -- Health when spawning (usually same as MaxHealth)
	RespawnDelay = 0, -- Delay before respawn after death (seconds) - 0 = instant
}

-- =============================================================================
-- HEALTH REGENERATION
-- =============================================================================

HealthConfig.Regeneration = {
	Enabled = false, -- Enable passive health regeneration
	Rate = 5, -- Health regenerated per interval
	Interval = 1, -- How often to regenerate (seconds)
	Delay = 5, -- Delay before regeneration starts after taking damage (seconds)
	MaxHealthPercent = 100, -- Max health % that can be regenerated to (100 = full health)
}

-- =============================================================================
-- DAMAGE MODIFIERS
-- =============================================================================

HealthConfig.Damage = {
	-- Damage multipliers for different body parts (if implemented)
	HeadshotMultiplier = 2.0, -- 2x damage for headshots
	BodyshotMultiplier = 1.0, -- Normal damage for body shots
	LimbshotMultiplier = 0.75, -- 0.75x damage for limb shots

	-- Fall damage settings
	FallDamage = {
		Enabled = false, -- Enable fall damage
		MinHeight = 30, -- Minimum fall height to take damage (studs)
		DamagePerStud = 2, -- Damage per stud fallen above MinHeight
		MaxDamage = 100, -- Maximum fall damage possible
	},
}

-- =============================================================================
-- DEATH SETTINGS
-- =============================================================================

HealthConfig.Death = {
	FallOffMapYThreshold = -100, -- Y position where player dies from falling off map (handled in GameplayConfig.Character.DeathYThreshold)
	RespawnAtSpawnPoint = true, -- Respawn at spawn point vs where player died
	KeepWeaponOnRespawn = true, -- Keep equipped weapon after respawn
}

-- =============================================================================
-- SHIELDS/ARMOR (For future implementation)
-- =============================================================================

HealthConfig.Shield = {
	Enabled = false, -- Enable shield/armor system
	MaxShield = 100, -- Maximum shield value
	ShieldRegenRate = 10, -- Shield regenerated per interval
	ShieldRegenInterval = 1, -- How often shield regenerates (seconds)
	ShieldRegenDelay = 3, -- Delay before shield starts regenerating after damage (seconds)
	ShieldAbsorbsAllDamage = false, -- true = shield takes all damage first, false = damage splits between shield and health
}

return HealthConfig
