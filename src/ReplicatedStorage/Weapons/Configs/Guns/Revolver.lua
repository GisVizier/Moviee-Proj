local RevolverConfig = {}

-- =============================================================================
-- WEAPON IDENTIFICATION
-- =============================================================================

RevolverConfig.WeaponInfo = {
	Name = "Revolver",
	Type = "Gun",
	DisplayName = "Revolver",
	Description = "A classic six-shooter with high damage and moderate fire rate",
}

-- =============================================================================
-- DAMAGE
-- =============================================================================

RevolverConfig.Damage = {
	-- Body damage is applied to any hitbox part other than the head
	BodyDamage = 35,

	-- Headshot damage is applied when hitting the head hitbox
	HeadshotDamage = 85,

	-- Damage falloff (optional, for future implementation)
	MinRange = 0, -- Range where max damage is dealt (studs)
	MaxRange = 200, -- Range where min damage is dealt (studs)
	MinDamageMultiplier = 0.5, -- Multiplier at max range (50% damage at max range)
}

-- =============================================================================
-- AMMO & RELOADING
-- =============================================================================

RevolverConfig.Ammo = {
	-- Magazine capacity
	MagSize = 6,

	-- Starting ammo in reserve
	DefaultReserveAmmo = 36,

	-- Maximum reserve ammo
	MaxReserveAmmo = 60,

	-- Reload time (seconds)
	ReloadTime = 2.5,

	-- Whether reload can be interrupted
	CanInterruptReload = false,

	-- Auto reload when magazine is empty
	AutoReload = true,
}

-- =============================================================================
-- FIRE RATE & BEHAVIOR
-- =============================================================================

RevolverConfig.FireRate = {
	-- Rounds per minute
	RPM = 120,

	-- Fire mode: "Semi" (single shot), "Auto" (hold to shoot), "Burst" (3-round burst)
	FireMode = "Semi",

	-- Burst settings (only used if FireMode = "Burst")
	BurstCount = 3, -- Shots per burst
	BurstDelay = 0.1, -- Delay between shots in a burst (seconds)
}

-- =============================================================================
-- ACCURACY & RECOIL
-- =============================================================================

RevolverConfig.Accuracy = {
	-- Hip fire spread (degrees)
	HipFireSpread = 2.5,

	-- Aim down sights spread (degrees)
	ADSSpread = 0.5,

	-- Recoil per shot (degrees)
	VerticalRecoil = 8,
	HorizontalRecoil = 3,

	-- Recoil recovery speed (degrees per second)
	RecoilRecovery = 15,
}

return RevolverConfig
