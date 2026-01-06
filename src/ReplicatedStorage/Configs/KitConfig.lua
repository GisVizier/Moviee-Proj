local KitConfig = {}

KitConfig.Input = {
	AbilityKey = Enum.KeyCode.F,
	UltimateKey = Enum.KeyCode.X,
}

KitConfig.Ultimate = {
	MaxCharge = 100,
	ChargePerDamage = 1,
	ChargePerKill = 15,
	ChargePerAssist = 5,
	StartingCharge = 0,
	ChargeDecayOnDeath = 0,
}

KitConfig.Kits = {
	Gojo = {
		DisplayName = "Gojo Satoru",
		Description = "Master of Infinity and Cursed Technique Reversal",

		Ability = {
			Name = "Infinity",
			Description = "Create a barrier that slows incoming projectiles",
			Cooldown = 12,
			Duration = 5,
			CanMoveWhileActive = true,
			CanShootWhileActive = true,

			Settings = {
				SlowRadius = 15,
				SlowMultiplier = 0.2,
				BlockMeleeAtClose = true,
				BlockMeleeRadius = 3,
			},

			Animation = "rbxassetid://0",
			Sound = "rbxassetid://0",
			VFX = "InfinityBarrier",
		},

		Ultimate = {
			Name = "Hollow Purple",
			Description = "Combine red and blue to create a devastating attack",
			ChargeRequired = 100,
			Duration = 2,
			CanMoveWhileActive = false,
			CanShootWhileActive = false,
			CastTime = 1.5,

			Settings = {
				Damage = 150,
				Radius = 8,
				Range = 100,
				TravelSpeed = 80,
				PullForce = 50,
			},

			Animation = "rbxassetid://0",
			Sound = "rbxassetid://0",
			VFX = "HollowPurple",
		},

		Passive = {
			Name = "Six Eyes",
			Description = "Enhanced perception and reduced cooldowns",

			Settings = {
				CooldownReduction = 0.1,
				ExtendedMinimap = true,
			},
		},
	},

	Sukuna = {
		DisplayName = "Ryomen Sukuna",
		Description = "King of Curses with devastating slashing attacks",

		Ability = {
			Name = "Dismantle",
			Description = "Send invisible slashes in a cone",
			Cooldown = 8,
			Duration = 0,
			CanMoveWhileActive = true,
			CanShootWhileActive = false,

			Settings = {
				Damage = 35,
				SlashCount = 3,
				ConeAngle = 45,
				Range = 25,
				SlashDelay = 0.1,
			},

			Animation = "rbxassetid://0",
			Sound = "rbxassetid://0",
			VFX = "DismantleSlash",
		},

		Ultimate = {
			Name = "Malevolent Shrine",
			Description = "Create a domain that continuously damages enemies",
			ChargeRequired = 100,
			Duration = 8,
			CanMoveWhileActive = true,
			CanShootWhileActive = true,
			CastTime = 2,

			Settings = {
				Radius = 30,
				DamagePerTick = 15,
				TickRate = 0.5,
				SlowMultiplier = 0.7,
			},

			Animation = "rbxassetid://0",
			Sound = "rbxassetid://0",
			VFX = "MalevolentShrine",
		},

		Passive = {
			Name = "Regeneration",
			Description = "Slowly regenerate health over time",

			Settings = {
				RegenRate = 2,
				RegenDelay = 5,
			},
		},
	},

	Template = {
		DisplayName = "Template Kit",
		Description = "Template for creating new kits",

		Ability = {
			Name = "Ability Name",
			Description = "Ability description",
			Cooldown = 10,
			Duration = 0,
			CanMoveWhileActive = true,
			CanShootWhileActive = true,

			Settings = {},

			Animation = "rbxassetid://0",
			Sound = "rbxassetid://0",
			VFX = "",
		},

		Ultimate = {
			Name = "Ultimate Name",
			Description = "Ultimate description",
			ChargeRequired = 100,
			Duration = 5,
			CanMoveWhileActive = true,
			CanShootWhileActive = false,
			CastTime = 1,

			Settings = {},

			Animation = "rbxassetid://0",
			Sound = "rbxassetid://0",
			VFX = "",
		},

		Passive = {
			Name = "Passive Name",
			Description = "Passive description",

			Settings = {},
		},
	},
}

function KitConfig:GetKit(kitName)
	return self.Kits[kitName]
end

function KitConfig:GetAbility(kitName)
	local kit = self:GetKit(kitName)
	if kit then
		return kit.Ability
	end
	return nil
end

function KitConfig:GetUltimate(kitName)
	local kit = self:GetKit(kitName)
	if kit then
		return kit.Ultimate
	end
	return nil
end

function KitConfig:GetPassive(kitName)
	local kit = self:GetKit(kitName)
	if kit then
		return kit.Passive
	end
	return nil
end

function KitConfig:GetAllKitNames()
	local names = {}
	for kitName in pairs(self.Kits) do
		if kitName ~= "Template" then
			table.insert(names, kitName)
		end
	end
	return names
end

function KitConfig:CalculateChargeFromDamage(damage)
	return damage * self.Ultimate.ChargePerDamage
end

function KitConfig:CalculateChargeFromKill()
	return self.Ultimate.ChargePerKill
end

return KitConfig
