local KitController = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local RemoteEvents = require(Locations.Modules.RemoteEvents)
local KitConfig = require(ReplicatedStorage.Configs.KitConfig)
local Log = require(Locations.Modules.Systems.Core.LogService)
local ServiceRegistry = require(Locations.Modules.Utils.ServiceRegistry)

KitController.CurrentKit = nil
KitController.KitName = nil
KitController.IsInitialized = false

KitController.UltCharge = 0
KitController.AbilityCooldownEnd = 0
KitController.IsAbilityActive = false
KitController.IsUltimateActive = false
KitController.IsCasting = false

--============================================================================
-- CALLBACKS
-- Set these to functions to receive ability/ultimate lifecycle events
--
-- Example usage:
-- KitController.OnAbilityInput = function(data)
--     print("Ability input pressed:", data.AbilityName)
--     -- Fires immediately on input (before server confirms)
-- end
-- KitController.OnAbilityStart = function(data)
--     print("Ability confirmed:", data.AbilityName)
-- end
-- KitController.OnAbilityEnd = function(data)
--     print("Ability ended:", data.AbilityName)
-- end
--============================================================================

-- Ability callbacks
KitController.OnAbilityInput = nil    -- Called immediately on input (data: { AbilityName, KitName })
KitController.OnAbilityStart = nil    -- Called when ability activates from server (data: { AbilityName, Duration, KitName })
KitController.OnAbilityEnd = nil      -- Called when ability duration ends (data: { AbilityName, KitName })
KitController.OnAbilityUsed = nil     -- Called with server response (data: { Success, Reason })

-- Ultimate callbacks
KitController.OnUltimateInput = nil   -- Called immediately on input (data: { UltimateName, KitName })
KitController.OnUltimateStart = nil   -- Called when ultimate activates from server (data: { UltimateName, Duration, CastTime, KitName })
KitController.OnUltimateCastEnd = nil -- Called when cast time finishes (data: { UltimateName, KitName })
KitController.OnUltimateEnd = nil     -- Called when ultimate duration ends (data: { UltimateName, KitName })
KitController.OnUltimateUsed = nil    -- Called with server response (data: { Success, Reason })

-- Charge callback
KitController.OnChargeChanged = nil   -- Called when ult charge changes (charge, oldCharge)

function KitController:Init()
	Log:RegisterCategory("KIT", "Kit abilities and ultimate management")

	self:SetupRemoteListeners()
	self:SetupInputListeners()

	Log:Info("KIT", "KitController initialized")
end

function KitController:SetupRemoteListeners()
	RemoteEvents:ConnectClient("AbilityUsed", function(data)
		self:OnAbilityUsedFromServer(data)
	end)

	RemoteEvents:ConnectClient("AbilityCooldownUpdate", function(cooldownEnd)
		self.AbilityCooldownEnd = cooldownEnd
		Log:Debug("KIT", "Cooldown updated", { CooldownEnd = cooldownEnd })
	end)

	RemoteEvents:ConnectClient("UltimateUsed", function(data)
		self:OnUltimateUsedFromServer(data)
	end)

	RemoteEvents:ConnectClient("UltChargeUpdate", function(charge)
		local oldCharge = self.UltCharge
		self.UltCharge = charge

		if self.OnChargeChanged then
			self.OnChargeChanged(charge, oldCharge)
		end

		Log:Debug("KIT", "Ult charge updated", { Charge = charge })
	end)

	RemoteEvents:ConnectClient("LoadoutData", function(data)
		if data.Loadout and data.Loadout.Kit then
			self:SetKit(data.Loadout.Kit.KitName)
		end
	end)
end

function KitController:SetupInputListeners()
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end

		if input.KeyCode == KitConfig.Input.AbilityKey then
			self:TryUseAbility()
		elseif input.KeyCode == KitConfig.Input.UltimateKey then
			self:TryUseUltimate()
		end
	end)
end

function KitController:SetKit(kitName)
	if not kitName then
		self.CurrentKit = nil
		self.KitName = nil
		self.IsInitialized = false
		return
	end

	local kitData = KitConfig:GetKit(kitName)
	if not kitData then
		Log:Warn("KIT", "Kit not found", { KitName = kitName })
		return
	end

	self.CurrentKit = kitData
	self.KitName = kitName
	self.IsInitialized = true
	self.AbilityCooldownEnd = 0
	self.IsAbilityActive = false
	self.IsUltimateActive = false

	Log:Info("KIT", "Kit set", {
		KitName = kitName,
		DisplayName = kitData.DisplayName,
	})
end

function KitController:TryUseAbility()
	if not self.IsInitialized or not self.CurrentKit then
		Log:Debug("KIT", "Cannot use ability - no kit equipped")
		return false
	end

	if self.IsCasting then
		Log:Debug("KIT", "Cannot use ability - currently casting")
		return false
	end

	if self.IsAbilityActive then
		Log:Debug("KIT", "Cannot use ability - ability already active")
		return false
	end

	local currentTime = tick()
	if currentTime < self.AbilityCooldownEnd then
		local remaining = self.AbilityCooldownEnd - currentTime
		Log:Debug("KIT", "Ability on cooldown", { Remaining = remaining })
		return false
	end

	local ability = self.CurrentKit.Ability
	if not ability then
		return false
	end

	if not ability.CanMoveWhileActive then
		local characterController = ServiceRegistry:GetController("CharacterController")
		if characterController and characterController:IsMoving() then
			Log:Debug("KIT", "Cannot use ability while moving")
			return false
		end
	end

	-- Fire input callback immediately (before server request)
	if self.OnAbilityInput then
		self.OnAbilityInput({
			AbilityName = ability.Name,
			KitName = self.KitName,
		})
	end

	RemoteEvents:FireServer("UseAbility", self.KitName)
	Log:Info("KIT", "Requesting ability use", { KitName = self.KitName, AbilityName = ability.Name })

	return true
end

function KitController:TryUseUltimate()
	if not self.IsInitialized or not self.CurrentKit then
		Log:Debug("KIT", "Cannot use ultimate - no kit equipped")
		return false
	end

	if self.IsCasting then
		Log:Debug("KIT", "Cannot use ultimate - currently casting")
		return false
	end

	if self.IsUltimateActive then
		Log:Debug("KIT", "Cannot use ultimate - ultimate already active")
		return false
	end

	local ultimate = self.CurrentKit.Ultimate
	if not ultimate then
		return false
	end

	local requiredCharge = ultimate.ChargeRequired or KitConfig.Ultimate.MaxCharge
	if self.UltCharge < requiredCharge then
		Log:Debug("KIT", "Not enough charge for ultimate", {
			Current = self.UltCharge,
			Required = requiredCharge,
		})
		return false
	end

	if not ultimate.CanMoveWhileActive then
		local characterController = ServiceRegistry:GetController("CharacterController")
		if characterController and characterController:IsMoving() then
			Log:Debug("KIT", "Cannot use ultimate while moving")
			return false
		end
	end

	-- Fire input callback immediately (before server request)
	if self.OnUltimateInput then
		self.OnUltimateInput({
			UltimateName = ultimate.Name,
			KitName = self.KitName,
		})
	end

	RemoteEvents:FireServer("UseUltimate", self.KitName)
	Log:Info("KIT", "Requesting ultimate use", { KitName = self.KitName, UltimateName = ultimate.Name })

	return true
end

function KitController:OnAbilityUsedFromServer(data)
	-- Always fire the raw server response callback
	if self.OnAbilityUsed then
		self.OnAbilityUsed(data)
	end

	if data.Success then
		self.IsAbilityActive = true
		self.AbilityCooldownEnd = tick() + (self.CurrentKit.Ability.Cooldown or 10)

		local abilityName = self.CurrentKit.Ability.Name
		local duration = self.CurrentKit.Ability.Duration or 0

		-- Fire OnAbilityStart callback
		if self.OnAbilityStart then
			self.OnAbilityStart({
				AbilityName = abilityName,
				Duration = duration,
				KitName = self.KitName,
			})
		end

		-- Schedule ability end
		if duration > 0 then
			task.delay(duration, function()
				self.IsAbilityActive = false

				-- Fire OnAbilityEnd callback
				if self.OnAbilityEnd then
					self.OnAbilityEnd({
						AbilityName = abilityName,
						KitName = self.KitName,
					})
				end

				Log:Debug("KIT", "Ability ended")
			end)
		else
			self.IsAbilityActive = false

			-- Instant ability - fire end callback immediately
			if self.OnAbilityEnd then
				self.OnAbilityEnd({
					AbilityName = abilityName,
					KitName = self.KitName,
				})
			end
		end

		Log:Info("KIT", "Ability activated", {
			AbilityName = abilityName,
			Duration = duration,
		})
	else
		Log:Warn("KIT", "Ability use denied", { Reason = data.Reason })
	end
end

function KitController:OnUltimateUsedFromServer(data)
	-- Always fire the raw server response callback
	if self.OnUltimateUsed then
		self.OnUltimateUsed(data)
	end

	if data.Success then
		self.IsUltimateActive = true
		self.IsCasting = true
		self.UltCharge = 0

		if self.OnChargeChanged then
			self.OnChargeChanged(0, KitConfig.Ultimate.MaxCharge)
		end

		local ultimateName = self.CurrentKit.Ultimate.Name
		local castTime = self.CurrentKit.Ultimate.CastTime or 0
		local duration = self.CurrentKit.Ultimate.Duration or 0

		-- Fire OnUltimateStart callback
		if self.OnUltimateStart then
			self.OnUltimateStart({
				UltimateName = ultimateName,
				Duration = duration,
				CastTime = castTime,
				KitName = self.KitName,
			})
		end

		-- Handle cast time completion
		if castTime > 0 then
			task.delay(castTime, function()
				self.IsCasting = false

				-- Fire OnUltimateCastEnd callback
				if self.OnUltimateCastEnd then
					self.OnUltimateCastEnd({
						UltimateName = ultimateName,
						KitName = self.KitName,
					})
				end

				Log:Debug("KIT", "Ultimate cast complete")
			end)
		else
			self.IsCasting = false

			-- Instant cast - fire cast end callback immediately
			if self.OnUltimateCastEnd then
				self.OnUltimateCastEnd({
					UltimateName = ultimateName,
					KitName = self.KitName,
				})
			end
		end

		-- Handle ultimate duration end
		if duration > 0 then
			task.delay(duration + castTime, function()
				self.IsUltimateActive = false

				-- Fire OnUltimateEnd callback
				if self.OnUltimateEnd then
					self.OnUltimateEnd({
						UltimateName = ultimateName,
						KitName = self.KitName,
					})
				end

				Log:Debug("KIT", "Ultimate ended")
			end)
		else
			-- No duration - end immediately after cast
			task.delay(castTime, function()
				self.IsUltimateActive = false

				-- Fire OnUltimateEnd callback
				if self.OnUltimateEnd then
					self.OnUltimateEnd({
						UltimateName = ultimateName,
						KitName = self.KitName,
					})
				end
			end)
		end

		Log:Info("KIT", "Ultimate activated", {
			UltimateName = ultimateName,
			CastTime = castTime,
			Duration = duration,
		})
	else
		Log:Warn("KIT", "Ultimate use denied", { Reason = data.Reason })
	end
end

function KitController:GetAbilityCooldownRemaining()
	local currentTime = tick()
	if currentTime >= self.AbilityCooldownEnd then
		return 0
	end
	return self.AbilityCooldownEnd - currentTime
end

function KitController:GetAbilityCooldownPercent()
	if not self.CurrentKit or not self.CurrentKit.Ability then
		return 0
	end

	local remaining = self:GetAbilityCooldownRemaining()
	local totalCooldown = self.CurrentKit.Ability.Cooldown or 10

	if remaining <= 0 then
		return 0
	end

	return remaining / totalCooldown
end

function KitController:GetUltChargePercent()
	return self.UltCharge / KitConfig.Ultimate.MaxCharge
end

function KitController:IsAbilityReady()
	return self:GetAbilityCooldownRemaining() <= 0 and not self.IsAbilityActive and not self.IsCasting
end

function KitController:IsUltimateReady()
	if not self.CurrentKit or not self.CurrentKit.Ultimate then
		return false
	end

	local requiredCharge = self.CurrentKit.Ultimate.ChargeRequired or KitConfig.Ultimate.MaxCharge
	return self.UltCharge >= requiredCharge and not self.IsUltimateActive and not self.IsCasting
end

function KitController:CanMove()
	if self.IsAbilityActive and self.CurrentKit and self.CurrentKit.Ability then
		return self.CurrentKit.Ability.CanMoveWhileActive
	end

	if self.IsUltimateActive and self.CurrentKit and self.CurrentKit.Ultimate then
		return self.CurrentKit.Ultimate.CanMoveWhileActive
	end

	if self.IsCasting then
		return false
	end

	return true
end

function KitController:CanShoot()
	if self.IsAbilityActive and self.CurrentKit and self.CurrentKit.Ability then
		return self.CurrentKit.Ability.CanShootWhileActive
	end

	if self.IsUltimateActive and self.CurrentKit and self.CurrentKit.Ultimate then
		return self.CurrentKit.Ultimate.CanShootWhileActive
	end

	if self.IsCasting then
		return false
	end

	return true
end

function KitController:GetCurrentKit()
	return self.CurrentKit
end

function KitController:GetKitName()
	return self.KitName
end

function KitController:GetPassive()
	if self.CurrentKit then
		return self.CurrentKit.Passive
	end
	return nil
end

function KitController:OnCharacterDied()
	self.IsAbilityActive = false
	self.IsUltimateActive = false
	self.IsCasting = false

	local chargeDecay = KitConfig.Ultimate.ChargeDecayOnDeath or 0
	if chargeDecay > 0 then
		self.UltCharge = math.max(0, self.UltCharge - chargeDecay)
		if self.OnChargeChanged then
			self.OnChargeChanged(self.UltCharge, self.UltCharge + chargeDecay)
		end
	end

	Log:Debug("KIT", "Character died, reset ability states")
end

function KitController:OnRoundReset()
	self.UltCharge = KitConfig.Ultimate.StartingCharge or 0
	self.AbilityCooldownEnd = 0
	self.IsAbilityActive = false
	self.IsUltimateActive = false
	self.IsCasting = false

	if self.OnChargeChanged then
		self.OnChargeChanged(self.UltCharge, 0)
	end

	Log:Info("KIT", "Round reset, kit state cleared")
end

--============================================================================
-- CALLBACK REGISTRATION HELPERS
-- Convenient methods for registering callbacks
--============================================================================

--[[
	Register ability lifecycle callbacks
	@param callbacks table - { OnInput = function, OnStart = function, OnEnd = function }

	Example:
	KitController:RegisterAbilityCallbacks({
		OnInput = function(data)
			print("Ability input pressed:", data.AbilityName)
			-- Immediate feedback on input (before server confirms)
		end,
		OnStart = function(data)
			print("Ability confirmed:", data.AbilityName)
			-- Play ability animation, show UI, etc.
		end,
		OnEnd = function(data)
			print("Ability ended:", data.AbilityName)
			-- Cleanup ability effects
		end,
	})
]]
function KitController:RegisterAbilityCallbacks(callbacks)
	if callbacks.OnInput then
		self.OnAbilityInput = callbacks.OnInput
	end
	if callbacks.OnStart then
		self.OnAbilityStart = callbacks.OnStart
	end
	if callbacks.OnEnd then
		self.OnAbilityEnd = callbacks.OnEnd
	end
	if callbacks.OnUsed then
		self.OnAbilityUsed = callbacks.OnUsed
	end
end

--[[
	Register ultimate lifecycle callbacks
	@param callbacks table - { OnInput = function, OnStart = function, OnCastEnd = function, OnEnd = function }

	Example:
	KitController:RegisterUltimateCallbacks({
		OnInput = function(data)
			print("Ultimate input pressed:", data.UltimateName)
			-- Immediate feedback on input (before server confirms)
		end,
		OnStart = function(data)
			print("Ultimate confirmed:", data.UltimateName)
			-- Play cast animation, show charging UI
		end,
		OnCastEnd = function(data)
			print("Cast complete:", data.UltimateName)
			-- Transition to active state
		end,
		OnEnd = function(data)
			print("Ultimate ended:", data.UltimateName)
			-- Cleanup ultimate effects
		end,
	})
]]
function KitController:RegisterUltimateCallbacks(callbacks)
	if callbacks.OnInput then
		self.OnUltimateInput = callbacks.OnInput
	end
	if callbacks.OnStart then
		self.OnUltimateStart = callbacks.OnStart
	end
	if callbacks.OnCastEnd then
		self.OnUltimateCastEnd = callbacks.OnCastEnd
	end
	if callbacks.OnEnd then
		self.OnUltimateEnd = callbacks.OnEnd
	end
	if callbacks.OnUsed then
		self.OnUltimateUsed = callbacks.OnUsed
	end
end

--[[
	Clear all registered callbacks
]]
function KitController:ClearAllCallbacks()
	self.OnAbilityInput = nil
	self.OnAbilityStart = nil
	self.OnAbilityEnd = nil
	self.OnAbilityUsed = nil
	self.OnUltimateInput = nil
	self.OnUltimateStart = nil
	self.OnUltimateCastEnd = nil
	self.OnUltimateEnd = nil
	self.OnUltimateUsed = nil
	self.OnChargeChanged = nil
end

return KitController
