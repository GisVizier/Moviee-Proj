--[[
	Attack.lua (Revolver)

	Handles firing the Revolver weapon with client-side hitscan.
]]

local Attack = {}

-- Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- Modules
local Locations = require(ReplicatedStorage.Modules.Locations)
local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun)
local HitscanSystem = require(Locations.Modules.Weapons.Systems.HitscanSystem)
local RemoteEvents = require(Locations.Modules.RemoteEvents)

local localPlayer = Players.LocalPlayer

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

	-- Perform client-side hitscan raycast
	local camera = workspace.CurrentCamera
	if not camera then
		warn("[Revolver] No camera found")
		return
	end

	local character = player.Character
	if not character then
		warn("[Revolver] No character found")
		return
	end

	-- Raycast from camera position in camera look direction
	-- This gives the most accurate representation of where the player is aiming
	local origin = camera.CFrame.Position
	local maxRange = config.Damage.MaxRange or 500
	local direction = camera.CFrame.LookVector * maxRange

	-- DEBUG: Print raycast details
	print("[Revolver] Raycast Origin:", origin)
	print("[Revolver] Raycast Direction:", direction)
	print("[Revolver] Raycast Max Range:", maxRange)

	-- DEBUG: Create visual raycast beam
	local beamAttachment0 = Instance.new("Attachment")
	local beamAttachment1 = Instance.new("Attachment")
	local beam = Instance.new("Beam")

	beamAttachment0.Parent = workspace.Terrain
	beamAttachment1.Parent = workspace.Terrain
	beamAttachment0.WorldPosition = origin

	-- Perform raycast using HitscanSystem
	local raycastResult = HitscanSystem:PerformRaycast(origin, direction, character, tostring(player.UserId))

	-- DEBUG: Visualize raycast path
	if raycastResult then
		beamAttachment1.WorldPosition = raycastResult.Position

		-- Check if we hit a player's hitbox or just a wall/object
		local isHitboxHit = HitscanSystem:IsHitboxPart(raycastResult.Instance)

		if isHitboxHit then
			beam.Color = ColorSequence.new(Color3.new(0, 1, 0)) -- Green = player hit
			print("[Revolver] DEBUG - HIT PLAYER HITBOX!")
		else
			beam.Color = ColorSequence.new(Color3.new(1, 1, 0)) -- Yellow = wall/object hit
			print("[Revolver] DEBUG - Hit wall/object (not a player)")
		end

		print("[Revolver] DEBUG - Hit Instance:", raycastResult.Instance:GetFullName())
		print("[Revolver] DEBUG - Hit Instance Parent:", raycastResult.Instance.Parent and raycastResult.Instance.Parent.Name or "nil")
		print("[Revolver] DEBUG - Hit Position:", raycastResult.Position)
		print("[Revolver] DEBUG - Distance:", raycastResult.Distance)
	else
		beamAttachment1.WorldPosition = origin + direction
		beam.Color = ColorSequence.new(Color3.new(1, 0, 0)) -- Red = complete miss
		print("[Revolver] DEBUG - No hit detected at all (missed everything)")
	end

	beam.Attachment0 = beamAttachment0
	beam.Attachment1 = beamAttachment1
	beam.Width0 = 0.1
	beam.Width1 = 0.1
	beam.FaceCamera = true
	beam.Parent = workspace.Terrain

	-- Cleanup after 2 seconds
	task.delay(2, function()
		beam:Destroy()
		beamAttachment0:Destroy()
		beamAttachment1:Destroy()
	end)

	-- Prepare hit data to send to server
	local hitData = {
		WeaponType = weaponInstance.WeaponType,
		WeaponName = weaponInstance.WeaponName,
		Origin = origin,
		Direction = direction,
		Timestamp = os.clock(),
	}

	-- If we hit something, add hit details
	if raycastResult then
		hitData.HitPosition = raycastResult.Position
		hitData.HitPartName = raycastResult.Instance.Name
		hitData.Distance = raycastResult.Distance

		-- Check if we hit a player's hitbox (not just a wall/object)
		local isHitboxHit = HitscanSystem:IsHitboxPart(raycastResult.Instance)

		if isHitboxHit then
			-- We hit a player's hitbox - add damage info
			hitData.IsHeadshot = HitscanSystem:IsHeadshot(raycastResult.Instance)
			hitData.TargetPlayer = HitscanSystem:GetPlayerFromHit(raycastResult.Instance)

			print("[Revolver] HIT PLAYER!", {
				Player = hitData.TargetPlayer and hitData.TargetPlayer.Name or "Unknown",
				Part = raycastResult.Instance.Name,
				Distance = raycastResult.Distance,
				Headshot = hitData.IsHeadshot,
			})

			-- DEBUG: Extra headshot verification
			if hitData.IsHeadshot then
				print("[Revolver] 🎯 HEADSHOT CONFIRMED! 🎯")
			else
				print("[Revolver] Body shot (Part: " .. raycastResult.Instance.Name .. ")")
			end
		else
			-- We hit a wall/object - no damage
			print("[Revolver] HIT WALL/OBJECT", {
				Object = raycastResult.Instance:GetFullName(),
				Distance = raycastResult.Distance,
			})
		end

		-- TODO: Show immediate client-side visual feedback
		-- TODO: Show hit marker (only if player hit)
		-- TODO: Create bullet tracer to hit position
		-- TODO: Create impact effect at hit position
	else
		print("[Revolver] COMPLETE MISS - no hit detected")

		-- TODO: Create bullet tracer to max range
	end

	-- Send hit data to server for validation and damage application
	RemoteEvents:FireServer("WeaponFired", hitData)

	-- TODO: Play fire animation
	-- TODO: Play fire sound
	-- TODO: Show muzzle flash
	-- TODO: Apply recoil to camera

	print("[Revolver] Ammo remaining:", state.CurrentAmmo, "/", config.Ammo.MagSize)

	-- For semi-auto, release attacking state after a brief delay
	if config.FireRate.FireMode == "Semi" then
		task.wait(0.1)
		state.IsAttacking = false
	end

	-- Auto reload if enabled and magazine is empty
	if state.CurrentAmmo <= 0 and config.Ammo.AutoReload and state.ReserveAmmo > 0 then
		print("[Revolver] Auto-reloading...")
		local WeaponManager = require(Locations.Modules.Weapons.Managers.WeaponManager)
		WeaponManager:ReloadWeapon(player, weaponInstance)
	end
end

return Attack
