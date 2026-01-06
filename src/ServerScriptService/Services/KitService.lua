local KitService = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local RemoteEvents = require(Locations.Modules.RemoteEvents)
local KitConfig = require(ReplicatedStorage.Configs.KitConfig)
local Log = require(Locations.Modules.Systems.Core.LogService)

KitService.PlayerKits = {}
KitService.PlayerUltCharge = {}
KitService.PlayerAbilityCooldowns = {}
KitService.PlayerActiveAbilities = {}
KitService.PlayerActiveUltimates = {}

function KitService:Init()
	Log:RegisterCategory("KIT_SERVICE", "Server-side kit ability management")

	self:SetupListeners()

	Players.PlayerRemoving:Connect(function(player)
		self:ClearPlayerData(player)
	end)

	Log:Info("KIT_SERVICE", "KitService initialized")
end

function KitService:SetupListeners()
	RemoteEvents:ConnectServer("UseAbility", function(player, kitName)
		self:HandleAbilityUse(player, kitName)
	end)

	RemoteEvents:ConnectServer("UseUltimate", function(player, kitName)
		self:HandleUltimateUse(player, kitName)
	end)
end

function KitService:SetPlayerKit(player, kitName)
	local kitData = KitConfig:GetKit(kitName)
	if not kitData then
		Log:Warn("KIT_SERVICE", "Invalid kit name", { Player = player.Name, Kit = kitName })
		return false
	end

	self.PlayerKits[player.UserId] = kitName
	self.PlayerUltCharge[player.UserId] = KitConfig.Ultimate.StartingCharge or 0
	self.PlayerAbilityCooldowns[player.UserId] = 0
	self.PlayerActiveAbilities[player.UserId] = false
	self.PlayerActiveUltimates[player.UserId] = false

	RemoteEvents:FireClient("UltChargeUpdate", player, self.PlayerUltCharge[player.UserId])

	Log:Info("KIT_SERVICE", "Player kit set", {
		Player = player.Name,
		Kit = kitName,
	})

	return true
end

function KitService:GetPlayerKit(player)
	return self.PlayerKits[player.UserId]
end

function KitService:GetPlayerUltCharge(player)
	return self.PlayerUltCharge[player.UserId] or 0
end

function KitService:HandleAbilityUse(player, kitName)
	local playerKit = self.PlayerKits[player.UserId]
	if not playerKit or playerKit ~= kitName then
		RemoteEvents:FireClient("AbilityUsed", player, {
			Success = false,
			Reason = "Invalid kit",
		})
		return
	end

	local kitData = KitConfig:GetKit(kitName)
	if not kitData or not kitData.Ability then
		RemoteEvents:FireClient("AbilityUsed", player, {
			Success = false,
			Reason = "No ability",
		})
		return
	end

	if self.PlayerActiveAbilities[player.UserId] then
		RemoteEvents:FireClient("AbilityUsed", player, {
			Success = false,
			Reason = "Ability active",
		})
		return
	end

	if self.PlayerActiveUltimates[player.UserId] then
		RemoteEvents:FireClient("AbilityUsed", player, {
			Success = false,
			Reason = "Ultimate active",
		})
		return
	end

	local currentTime = tick()
	local cooldownEnd = self.PlayerAbilityCooldowns[player.UserId] or 0
	if currentTime < cooldownEnd then
		RemoteEvents:FireClient("AbilityUsed", player, {
			Success = false,
			Reason = "On cooldown",
		})
		return
	end

	local ability = kitData.Ability
	local cooldown = ability.Cooldown or 10

	local passive = kitData.Passive
	if passive and passive.Settings and passive.Settings.CooldownReduction then
		cooldown = cooldown * (1 - passive.Settings.CooldownReduction)
	end

	self.PlayerAbilityCooldowns[player.UserId] = currentTime + cooldown
	self.PlayerActiveAbilities[player.UserId] = true

	RemoteEvents:FireClient("AbilityUsed", player, {
		Success = true,
		AbilityName = ability.Name,
		Duration = ability.Duration,
	})

	RemoteEvents:FireClient("AbilityCooldownUpdate", player, self.PlayerAbilityCooldowns[player.UserId])

	Log:Info("KIT_SERVICE", "Ability used", {
		Player = player.Name,
		Kit = kitName,
		Ability = ability.Name,
	})

	local duration = ability.Duration or 0
	if duration > 0 then
		task.delay(duration, function()
			if self.PlayerActiveAbilities[player.UserId] then
				self.PlayerActiveAbilities[player.UserId] = false
				Log:Debug("KIT_SERVICE", "Ability ended", { Player = player.Name })
			end
		end)
	else
		self.PlayerActiveAbilities[player.UserId] = false
	end
end

function KitService:HandleUltimateUse(player, kitName)
	local playerKit = self.PlayerKits[player.UserId]
	if not playerKit or playerKit ~= kitName then
		RemoteEvents:FireClient("UltimateUsed", player, {
			Success = false,
			Reason = "Invalid kit",
		})
		return
	end

	local kitData = KitConfig:GetKit(kitName)
	if not kitData or not kitData.Ultimate then
		RemoteEvents:FireClient("UltimateUsed", player, {
			Success = false,
			Reason = "No ultimate",
		})
		return
	end

	if self.PlayerActiveUltimates[player.UserId] then
		RemoteEvents:FireClient("UltimateUsed", player, {
			Success = false,
			Reason = "Ultimate active",
		})
		return
	end

	local ultimate = kitData.Ultimate
	local requiredCharge = ultimate.ChargeRequired or KitConfig.Ultimate.MaxCharge
	local currentCharge = self.PlayerUltCharge[player.UserId] or 0

	if currentCharge < requiredCharge then
		RemoteEvents:FireClient("UltimateUsed", player, {
			Success = false,
			Reason = "Not enough charge",
		})
		return
	end

	self.PlayerUltCharge[player.UserId] = 0
	self.PlayerActiveUltimates[player.UserId] = true

	RemoteEvents:FireClient("UltimateUsed", player, {
		Success = true,
		UltimateName = ultimate.Name,
		CastTime = ultimate.CastTime,
		Duration = ultimate.Duration,
	})

	RemoteEvents:FireClient("UltChargeUpdate", player, 0)

	Log:Info("KIT_SERVICE", "Ultimate used", {
		Player = player.Name,
		Kit = kitName,
		Ultimate = ultimate.Name,
	})

	local castTime = ultimate.CastTime or 0
	local duration = ultimate.Duration or 0
	local totalDuration = castTime + duration

	if totalDuration > 0 then
		task.delay(totalDuration, function()
			if self.PlayerActiveUltimates[player.UserId] then
				self.PlayerActiveUltimates[player.UserId] = false
				Log:Debug("KIT_SERVICE", "Ultimate ended", { Player = player.Name })
			end
		end)
	else
		self.PlayerActiveUltimates[player.UserId] = false
	end
end

function KitService:GrantUltCharge(player, amount)
	if not self.PlayerKits[player.UserId] then
		return
	end

	local currentCharge = self.PlayerUltCharge[player.UserId] or 0
	local maxCharge = KitConfig.Ultimate.MaxCharge

	local newCharge = math.min(currentCharge + amount, maxCharge)
	self.PlayerUltCharge[player.UserId] = newCharge

	RemoteEvents:FireClient("UltChargeUpdate", player, newCharge)

	Log:Debug("KIT_SERVICE", "Ult charge granted", {
		Player = player.Name,
		Amount = amount,
		NewTotal = newCharge,
	})
end

function KitService:GrantChargeFromDamage(player, damage)
	local chargeAmount = KitConfig:CalculateChargeFromDamage(damage)
	self:GrantUltCharge(player, chargeAmount)
end

function KitService:GrantChargeFromKill(player)
	local chargeAmount = KitConfig:CalculateChargeFromKill()
	self:GrantUltCharge(player, chargeAmount)
end

function KitService:GrantChargeFromAssist(player)
	local chargeAmount = KitConfig.Ultimate.ChargePerAssist or 5
	self:GrantUltCharge(player, chargeAmount)
end

function KitService:ResetUltCharge(player)
	self.PlayerUltCharge[player.UserId] = 0
	RemoteEvents:FireClient("UltChargeUpdate", player, 0)

	Log:Debug("KIT_SERVICE", "Ult charge reset", { Player = player.Name })
end

function KitService:OnPlayerDeath(player)
	self.PlayerActiveAbilities[player.UserId] = false
	self.PlayerActiveUltimates[player.UserId] = false

	local chargeDecay = KitConfig.Ultimate.ChargeDecayOnDeath or 0
	if chargeDecay > 0 then
		local currentCharge = self.PlayerUltCharge[player.UserId] or 0
		local newCharge = math.max(0, currentCharge - chargeDecay)
		self.PlayerUltCharge[player.UserId] = newCharge
		RemoteEvents:FireClient("UltChargeUpdate", player, newCharge)
	end

	Log:Debug("KIT_SERVICE", "Player death processed", { Player = player.Name })
end

function KitService:OnRoundReset()
	for userId, _ in pairs(self.PlayerKits) do
		self.PlayerUltCharge[userId] = KitConfig.Ultimate.StartingCharge or 0
		self.PlayerAbilityCooldowns[userId] = 0
		self.PlayerActiveAbilities[userId] = false
		self.PlayerActiveUltimates[userId] = false

		local player = Players:GetPlayerByUserId(userId)
		if player then
			RemoteEvents:FireClient("UltChargeUpdate", player, self.PlayerUltCharge[userId])
		end
	end

	Log:Info("KIT_SERVICE", "Round reset, all kit states cleared")
end

function KitService:IsAbilityActive(player)
	return self.PlayerActiveAbilities[player.UserId] or false
end

function KitService:IsUltimateActive(player)
	return self.PlayerActiveUltimates[player.UserId] or false
end

function KitService:CanPlayerMove(player)
	local kitName = self.PlayerKits[player.UserId]
	if not kitName then
		return true
	end

	local kitData = KitConfig:GetKit(kitName)
	if not kitData then
		return true
	end

	if self.PlayerActiveAbilities[player.UserId] and kitData.Ability then
		return kitData.Ability.CanMoveWhileActive
	end

	if self.PlayerActiveUltimates[player.UserId] and kitData.Ultimate then
		return kitData.Ultimate.CanMoveWhileActive
	end

	return true
end

function KitService:CanPlayerShoot(player)
	local kitName = self.PlayerKits[player.UserId]
	if not kitName then
		return true
	end

	local kitData = KitConfig:GetKit(kitName)
	if not kitData then
		return true
	end

	if self.PlayerActiveAbilities[player.UserId] and kitData.Ability then
		return kitData.Ability.CanShootWhileActive
	end

	if self.PlayerActiveUltimates[player.UserId] and kitData.Ultimate then
		return kitData.Ultimate.CanShootWhileActive
	end

	return true
end

function KitService:ClearPlayerData(player)
	self.PlayerKits[player.UserId] = nil
	self.PlayerUltCharge[player.UserId] = nil
	self.PlayerAbilityCooldowns[player.UserId] = nil
	self.PlayerActiveAbilities[player.UserId] = nil
	self.PlayerActiveUltimates[player.UserId] = nil

	Log:Debug("KIT_SERVICE", "Cleared kit data for player", { Player = player.Name })
end

return KitService
