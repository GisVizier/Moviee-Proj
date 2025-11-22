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

-- Constants
local localPlayer = Players.LocalPlayer

-- State
WeaponController.CurrentWeapon = nil
WeaponController.IsInputConnected = false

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
	task.wait(2)

	-- Check if character still exists
	if not character or not character.Parent then
		LogService:Warn("WEAPON", "Character destroyed before weapon could be equipped")
		return
	end

	-- Equip default weapon (Revolver)
	self:EquipDefaultWeapon()
end

--[[
	Equip the default weapon (Revolver)
]]
function WeaponController:EquipDefaultWeapon()
	LogService:Info("WEAPON", "Equipping default weapon (Revolver)")

	-- Initialize weapon instance
	local weaponInstance = WeaponManager:InitializeWeapon(localPlayer, "Gun", "Revolver")

	if not weaponInstance then
		LogService:Error("WEAPON", "Failed to initialize Revolver weapon")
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

	LogService:Info("WEAPON", "Revolver equipped successfully")
end

--[[
	Setup input handling for weapon firing
]]
function WeaponController:SetupInput()
	if self.IsInputConnected then
		LogService:Warn("WEAPON", "Input already connected")
		return
	end

	-- Fire weapon on left mouse button
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then return end

		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			self:FireWeapon()
		elseif input.KeyCode == Enum.KeyCode.R then
			self:ReloadWeapon()
		end
	end)

	self.IsInputConnected = true
	LogService:Info("WEAPON", "Weapon input connected (Left Mouse = Fire, R = Reload)")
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
