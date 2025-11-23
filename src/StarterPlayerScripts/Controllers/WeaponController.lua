--!strict
-- WeaponController.lua
-- Handles weapon initialization, equipping, and firing for the local player

local WeaponController = {}

-- Services
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local WeaponManager = require(Locations.Modules.Weapons.Managers.WeaponManager)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local Config = require(Locations.Modules.Config)

-- Constants
local localPlayer = Players.LocalPlayer

-- State
WeaponController.CurrentWeapon = nil
WeaponController.IsInputConnected = false
WeaponController.IsFiring = false
WeaponController.FireConnection = nil
WeaponController.BurstShotsFired = 0

--[[
	Initialize the weapon controller
]]
function WeaponController:Init()
	LogService:RegisterCategory("WEAPON", "Weapon system client-side management")

	LogService:Info("WEAPON", "WeaponController initialized")

	-- Setup input handling
	self:SetupInput()

	-- Auto-equip weapon when character spawns
	localPlayer.CharacterAdded:Connect(function(character)
		self:OnCharacterSpawned(character)
	end)

	-- Check if character already exists
	if localPlayer.Character then
		self:OnCharacterSpawned(localPlayer.Character)
	end
end

--[[
	Handle character spawn - equip default weapon
]]
function WeaponController:OnCharacterSpawned(character)
	LogService:Info("WEAPON", "Character spawned, waiting to equip weapon", {
		Character = character.Name,
	})

	-- Wait for character to fully load
	task.wait(Config.Weapon.Equip.SpawnDelay)

	-- Check if character still exists
	if not character or not character.Parent then
		LogService:Warn("WEAPON", "Character destroyed before weapon could be equipped")
		return
	end

	-- Equip default weapon from config
	self:EquipDefaultWeapon()
end

--[[
	Equip the default weapon from config
]]
function WeaponController:EquipDefaultWeapon()
	local defaultWeapon = Config.Weapon.DefaultWeapon

	LogService:Info("WEAPON", "Equipping default weapon", {
		Type = defaultWeapon.Type,
		Name = defaultWeapon.Name,
	})

	-- Initialize weapon instance from config
	local weaponInstance = WeaponManager:InitializeWeapon(localPlayer, defaultWeapon.Type, defaultWeapon.Name)

	if not weaponInstance then
		LogService:Error("WEAPON", "Failed to initialize weapon", {
			Type = defaultWeapon.Type,
			Name = defaultWeapon.Name,
		})
		return
	end

	LogService:Info("WEAPON", "Weapon instance created", {
		Type = weaponInstance.WeaponType,
		Name = weaponInstance.WeaponName,
		Ammo = weaponInstance.State.CurrentAmmo .. "/" .. weaponInstance.Config.Ammo.MagSize,
	})

	-- Equip the weapon
	WeaponManager:EquipWeapon(localPlayer, weaponInstance)

	-- Store current weapon reference
	self.CurrentWeapon = weaponInstance

	LogService:Info("WEAPON", "Default weapon equipped successfully", {
		Name = defaultWeapon.Name,
	})
end

--[[
	Setup input handling for weapon firing
]]
function WeaponController:SetupInput()
	if self.IsInputConnected then
		LogService:Warn("WEAPON", "Input already connected")
		return
	end

	-- Handle input began (mouse button pressed, reload key)
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end

		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:StartFiring()
		elseif input.KeyCode == Enum.KeyCode.R then
			self:ReloadWeapon()
		end
	end)

	-- Handle input ended (mouse button released)
	UserInputService.InputEnded:Connect(function(input, gameProcessed)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:StopFiring()
		end
	end)

	self.IsInputConnected = true
	LogService:Info("WEAPON", "Weapon input connected (Left Mouse = Fire, R = Reload)")
end

--[[
	Start firing the weapon (called when mouse button is pressed)
]]
function WeaponController:StartFiring()
	if self.IsFiring then
		return
	end

	self.IsFiring = true

	-- Check fire mode
	if not self.CurrentWeapon then
		self.IsFiring = false
		return
	end

	local fireMode = self.CurrentWeapon.Config.FireRate.FireMode

	if fireMode == "Semi" then
		-- Semi-auto: fire once per click
		self:FireWeapon()
	elseif fireMode == "Auto" then
		-- Auto: check cooldown and fire when ready
		local RunService = game:GetService("RunService")
		local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun)

		self.FireConnection = RunService.Heartbeat:Connect(function()
			if not self.IsFiring then
				-- User released button, stop
				if self.FireConnection then
					self.FireConnection:Disconnect()
					self.FireConnection = nil
				end
				return
			end

			if not self.CurrentWeapon then
				-- Weapon removed, stop
				self.IsFiring = false
				if self.FireConnection then
					self.FireConnection:Disconnect()
					self.FireConnection = nil
				end
				return
			end

			-- Check if reloading - stop auto-fire (user must release and press again)
			if self.CurrentWeapon.State.IsReloading then
				self.IsFiring = false
				if self.FireConnection then
					self.FireConnection:Disconnect()
					self.FireConnection = nil
				end
				return
			end

			-- Check cooldown before attempting to fire
			local state = self.CurrentWeapon.State
			local cooldown = BaseGun.GetFireCooldown(self.CurrentWeapon)
			local currentTime = tick()

			if currentTime - state.LastFireTime >= cooldown then
				-- Cooldown ready, attempt to fire
				self:FireWeapon()
			end
			-- If cooldown not ready, just wait for next frame (no spam)
		end)
	elseif fireMode == "Burst" then
		-- Burst: fire a set number of rounds per click
		local RunService = game:GetService("RunService")
		local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun)
		local burstConfig = self.CurrentWeapon.Config.FireRate

		self.BurstShotsFired = 0

		self.FireConnection = RunService.Heartbeat:Connect(function()
			if not self.CurrentWeapon then
				-- Weapon removed, stop
				self.IsFiring = false
				if self.FireConnection then
					self.FireConnection:Disconnect()
					self.FireConnection = nil
				end
				return
			end

			-- Check if reloading - stop burst (user must release and press again)
			if self.CurrentWeapon.State.IsReloading then
				self.IsFiring = false
				self.BurstShotsFired = 0
				if self.FireConnection then
					self.FireConnection:Disconnect()
					self.FireConnection = nil
				end
				return
			end

			-- Check if burst is complete
			if self.BurstShotsFired >= burstConfig.BurstCount then
				self.IsFiring = false
				self.BurstShotsFired = 0
				if self.FireConnection then
					self.FireConnection:Disconnect()
					self.FireConnection = nil
				end
				return
			end

			-- Check cooldown before attempting to fire (use BurstDelay instead of normal cooldown)
			local state = self.CurrentWeapon.State
			local cooldown = burstConfig.BurstDelay or 0.1
			local currentTime = tick()

			if currentTime - state.LastFireTime >= cooldown then
				-- Cooldown ready, fire next burst shot
				self:FireWeapon()
				self.BurstShotsFired = self.BurstShotsFired + 1
			end
		end)
	end
end

--[[
	Stop firing the weapon (called when mouse button is released)
]]
function WeaponController:StopFiring()
	self.IsFiring = false
	self.BurstShotsFired = 0

	-- Disconnect auto-fire/burst if active
	if self.FireConnection then
		self.FireConnection:Disconnect()
		self.FireConnection = nil
	end
end

--[[
	Fire the currently equipped weapon
]]
function WeaponController:FireWeapon()
	if not self.CurrentWeapon then
		LogService:Debug("WEAPON", "No weapon equipped")
		return
	end

	-- Call attack through WeaponManager
	WeaponManager:AttackWeapon(localPlayer, self.CurrentWeapon)
end

--[[
	Reload the currently equipped weapon
]]
function WeaponController:ReloadWeapon()
	if not self.CurrentWeapon then
		LogService:Debug("WEAPON", "No weapon equipped")
		return
	end

	-- Call reload through WeaponManager
	WeaponManager:ReloadWeapon(localPlayer, self.CurrentWeapon)
end

--[[
	Unequip the current weapon
]]
function WeaponController:UnequipCurrentWeapon()
	if not self.CurrentWeapon then
		return
	end

	WeaponManager:UnequipWeapon(localPlayer, self.CurrentWeapon)
	self.CurrentWeapon = nil

	LogService:Info("WEAPON", "Weapon unequipped")
end

return WeaponController
