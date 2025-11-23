--[[
	Attack.lua (Revolver)

	Handles firing the Revolver weapon with client-side hitscan.
]]

local Attack = {}

-- Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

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
	local isHeadshotHit = false
	if raycastResult then
		beamAttachment1.WorldPosition = raycastResult.Position

		-- Check if we hit a player's hitbox or just a wall/object
		local isHitboxHit = HitscanSystem:IsHitboxPart(raycastResult.Instance)

		if isHitboxHit then
			-- Check if headshot
			isHeadshotHit = HitscanSystem:IsHeadshot(raycastResult.Instance)

			if isHeadshotHit then
				beam.Color = ColorSequence.new(Color3.new(1, 0, 0)) -- Red = headshot
				print("[Revolver] DEBUG - HEADSHOT!")
			else
				beam.Color = ColorSequence.new(Color3.new(0, 1, 0)) -- Green = body shot
				print("[Revolver] DEBUG - HIT PLAYER BODY!")
			end
		else
			beam.Color = ColorSequence.new(Color3.new(0, 0, 0)) -- Black = wall/object hit
			print("[Revolver] DEBUG - Hit wall/object (not a player)")
		end

		print("[Revolver] DEBUG - Hit Instance:", raycastResult.Instance:GetFullName())
		print("[Revolver] DEBUG - Hit Instance Parent:", raycastResult.Instance.Parent and raycastResult.Instance.Parent.Name or "nil")
		print("[Revolver] DEBUG - Hit Position:", raycastResult.Position)
		print("[Revolver] DEBUG - Distance:", raycastResult.Distance)
	else
		beamAttachment1.WorldPosition = origin + direction
		beam.Color = ColorSequence.new(Color3.new(0, 0, 0)) -- Black = complete miss
		print("[Revolver] DEBUG - No hit detected at all (missed everything)")
	end

	beam.Attachment0 = beamAttachment0
	beam.Attachment1 = beamAttachment1
	beam.Width0 = 0.1
	beam.Width1 = 0.1
	beam.FaceCamera = true
	beam.Transparency = NumberSequence.new(0) -- Start fully opaque
	beam.Parent = workspace.Terrain

	-- Fade out and cleanup after duration
	local fadeOutDuration = 0.5 -- Time to fade out (seconds)
	local totalDuration = 2 -- Total time before cleanup (seconds)

	-- Manual fade using NumberSequence (since it can't be tweened directly)
	task.delay(totalDuration - fadeOutDuration, function()
		if beam and beam.Parent then
			-- Smoothly fade out by interpolating transparency over time
			local startTime = tick()
			local fadeConnection
			fadeConnection = RunService.RenderStepped:Connect(function()
				local elapsed = tick() - startTime
				local alpha = math.min(elapsed / fadeOutDuration, 1)

				if beam and beam.Parent then
					beam.Transparency = NumberSequence.new(alpha) -- 0 to 1
				end

				if alpha >= 1 then
					if fadeConnection then
						fadeConnection:Disconnect()
					end
				end
			end)
		end
	end)

	-- Cleanup after total duration
	task.delay(totalDuration, function()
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

	-- Release attacking state after a brief delay (for both Semi and Auto)
	-- This allows the fire rate cooldown to work properly
	task.wait(0.1)
	state.IsAttacking = false

	-- Auto reload if enabled and magazine is empty
	if state.CurrentAmmo <= 0 and config.Ammo.AutoReload and state.ReserveAmmo > 0 then
		print("[Revolver] Auto-reloading...")
		local WeaponManager = require(Locations.Modules.Weapons.Managers.WeaponManager)
		WeaponManager:ReloadWeapon(player, weaponInstance)
	end
end

return Attack
