--[[
	Attack.lua (Revolver)

	Handles firing the Revolver weapon.
]]

local Attack = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- Modules
local Locations = require(ReplicatedStorage.Modules.Locations)
local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun)

--[[
	Execute the attack action
	@param weaponInstance table - The weapon instance
]]
function Attack.Execute(weaponInstance)
	local player = weaponInstance.Player
	local config = weaponInstance.Config
	local state = weaponInstance.State

	-- Check if can fire
	if not BaseGun.CanFire(weaponInstance) then
		print("[Revolver] Cannot fire - conditions not met")

		-- Play dry fire sound if out of ammo
		if state.CurrentAmmo <= 0 then
			-- TODO: Play dry fire sound
			print("[Revolver] Out of ammo - dry fire")
		end

		return
	end

	-- Check fire rate cooldown
	local currentTime = tick()
	local cooldown = BaseGun.GetFireCooldown(weaponInstance)

	if currentTime - state.LastFireTime < cooldown then
		print("[Revolver] Cooldown not ready")
		return
	end

	print("[Revolver] Firing for player:", player.Name)

	-- Set attacking state
	state.IsAttacking = true
	state.LastFireTime = currentTime

	-- Consume ammo
	BaseGun.ConsumeAmmo(weaponInstance, 1)

	-- TODO: Perform raycast for hit detection
	-- TODO: Apply damage to hit target
	-- TODO: Play fire animation
	-- TODO: Play fire sound
	-- TODO: Show muzzle flash
	-- TODO: Apply recoil to camera
	-- TODO: Create bullet trail/tracer

	print("[Revolver] Ammo remaining:", state.CurrentAmmo, "/", config.Ammo.MagSize)

	-- For semi-auto, release attacking state after a brief delay
	if config.FireRate.FireMode == "Semi" then
		task.wait(0.1)
		state.IsAttacking = false
	end

	-- Auto reload if enabled and magazine is empty
	if state.CurrentAmmo <= 0 and config.Ammo.AutoReload and state.ReserveAmmo > 0 then
		print("[Revolver] Auto-reloading...")
		-- TODO: Call reload action through WeaponManager
	end
end

return Attack
