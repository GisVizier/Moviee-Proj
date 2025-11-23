local WeaponConfig = {}

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WeaponConfigsFolder = script

-- Import weapon configurations by category
WeaponConfig.Guns = {
	Revolver = require(WeaponConfigsFolder.Guns.Revolver),
	Shotgun = require(WeaponConfigsFolder.Guns.Shotgun),
}

WeaponConfig.Melee = {
	Knife = require(WeaponConfigsFolder.Melee.Knife),
}

-- Helper function to get weapon config by type and name
function WeaponConfig:GetWeaponConfig(weaponType, weaponName)
	if weaponType == "Gun" and self.Guns[weaponName] then
		return self.Guns[weaponName]
	elseif weaponType == "Melee" and self.Melee[weaponName] then
		return self.Melee[weaponName]
	end
	warn("[WeaponConfig] Unknown weapon:", weaponType, weaponName)
	return nil
end

-- Get all weapon names by type
function WeaponConfig:GetWeaponsByType(weaponType)
	if weaponType == "Gun" then
		return self.Guns
	elseif weaponType == "Melee" then
		return self.Melee
	end
	return {}
end

return WeaponConfig
