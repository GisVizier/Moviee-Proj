--!strict
-- WeaponHitService.lua
-- Server-side weapon hit validation and damage application
-- Validates client-side raycasts to prevent exploiting

local WeaponHitService = {}

-- Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local RemoteEvents = require(Locations.Modules.RemoteEvents)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local HitscanSystem = require(Locations.Modules.Weapons.Systems.HitscanSystem)
local WeaponConfig = require(Locations.Modules.Weapons.Configs)

-- Configuration (tolerance-based validation)
local MAX_DISTANCE_TOLERANCE = 50 -- studs - accounts for lag and movement
local MAX_TIME_TOLERANCE = 0.5 -- seconds - max age of hit data before rejecting

--[[
	Initializes the WeaponHitService
	Sets up RemoteEvent listeners for weapon firing
]]
function WeaponHitService:Init()
	LogService:RegisterCategory("WEAPON_HIT", "Weapon hit validation and damage application")

	-- Listen for weapon fire events from clients
	RemoteEvents:ConnectServer("WeaponFired", function(player, hitData)
		self:ValidateAndProcessHit(player, hitData)
	end)

	LogService:Info("WEAPON_HIT", "WeaponHitService initialized")
end

--[[
	Validates client-provided hit data and processes damage if valid

	Validation steps:
	1. Time validation (reject old hits)
	2. Distance validation (check if within weapon range + tolerance)
	3. Server-side raycast (confirm hit is reasonable)
	4. Apply damage if all checks pass

	@param player - The player who fired the weapon
	@param hitData - Table containing:
		- WeaponType: "Gun" or "Melee"
		- WeaponName: "Revolver", "Knife", etc.
		- Origin: Vector3 - Starting position of raycast
		- Direction: Vector3 - Direction vector (includes distance as magnitude)
		- HitPosition: Vector3 or nil - Where the client's raycast hit
		- HitPartName: string or nil - Name of the part that was hit
		- Distance: number or nil - Distance to hit
		- Timestamp: number - os.clock() when client fired
		- TargetPlayer: Player or nil - Player who was hit
		- IsHeadshot: boolean or nil - Whether this was a headshot
]]
function WeaponHitService:ValidateAndProcessHit(player: Player, hitData: any)
	local character = player.Character
	if not character then
		LogService:Debug("WEAPON_HIT", "Player has no character", { Player = player.Name })
		return
	end

	-- Validate hit data structure
	if type(hitData) ~= "table" then
		LogService:Warn("WEAPON_HIT", "Invalid hitData type", { Player = player.Name })
		return
	end

	-- Get weapon config
	local weaponConfig = WeaponConfig:GetWeaponConfig(hitData.WeaponType, hitData.WeaponName)
	if not weaponConfig then
		LogService:Warn("WEAPON_HIT", "Invalid weapon config", {
			Player = player.Name,
			WeaponType = hitData.WeaponType,
			WeaponName = hitData.WeaponName,
		})
		return
	end

	-- Time validation - reject hits that are too old
	local currentTime = os.clock()
	local timeDiff = currentTime - (hitData.Timestamp or 0)
	if timeDiff > MAX_TIME_TOLERANCE then
		LogService:Warn("WEAPON_HIT", "Hit too old", {
			Player = player.Name,
			TimeDiff = timeDiff,
			MaxTolerance = MAX_TIME_TOLERANCE,
		})
		return
	end

	-- If no hit, just log and return (client missed)
	if not hitData.HitPosition then
		LogService:Debug("WEAPON_HIT", "Client missed shot", {
			Player = player.Name,
			Weapon = hitData.WeaponName,
		})
		return
	end

	-- Distance validation - check if hit is within weapon range + tolerance
	local shooterPosition = character.PrimaryPart.Position
	local clientDistance = (hitData.HitPosition - shooterPosition).Magnitude

	-- Get max range from weapon config
	local maxRange = 500 -- Default
	if weaponConfig.Damage and weaponConfig.Damage.MaxRange then
		maxRange = weaponConfig.Damage.MaxRange
	elseif weaponConfig.Raycast and weaponConfig.Raycast.MaxRange then
		maxRange = weaponConfig.Raycast.MaxRange
	elseif weaponConfig.Attack and weaponConfig.Attack.Range then
		maxRange = weaponConfig.Attack.Range
	end

	if clientDistance > maxRange + MAX_DISTANCE_TOLERANCE then
		LogService:Warn("WEAPON_HIT", "Distance check failed", {
			Player = player.Name,
			Distance = clientDistance,
			MaxRange = maxRange,
			Tolerance = MAX_DISTANCE_TOLERANCE,
		})
		return
	end

	-- Server-side raycast validation
	-- We raycast from the shooter's current position toward the target
	local direction = hitData.Direction
	if not direction or typeof(direction) ~= "Vector3" then
		LogService:Warn("WEAPON_HIT", "Invalid direction vector", { Player = player.Name })
		return
	end

	-- Perform server raycast
	local serverResult = HitscanSystem:PerformRaycast(shooterPosition, direction, character, tostring(player.UserId))

	if serverResult then
		-- Check if server hit is close to client hit (within tolerance)
		local hitDifference = (serverResult.Position - hitData.HitPosition).Magnitude

		if hitDifference < MAX_DISTANCE_TOLERANCE then
			-- Valid hit - determine headshot and apply damage
			local isHeadshot = HitscanSystem:IsHeadshot(serverResult.Instance)
			local targetPlayer = HitscanSystem:GetPlayerFromHit(serverResult.Instance)

			if targetPlayer then
				-- Calculate final damage (with distance falloff if applicable)
				local finalDamage = self:CalculateDamage(weaponConfig, serverResult.Distance, isHeadshot)

				-- Apply damage
				self:ApplyDamage(targetPlayer, finalDamage, player, isHeadshot, serverResult.Instance.Name)

				LogService:Debug("WEAPON_HIT", "Valid hit confirmed", {
					Shooter = player.Name,
					Target = targetPlayer.Name,
					Damage = finalDamage,
					Headshot = isHeadshot,
					Distance = serverResult.Distance,
					HitPart = serverResult.Instance.Name,
				})
			else
				LogService:Warn("WEAPON_HIT", "Could not find target player from hit", {
					Player = player.Name,
					HitPart = serverResult.Instance:GetFullName(),
				})
			end
		else
			LogService:Warn("WEAPON_HIT", "Hit position mismatch", {
				Player = player.Name,
				Difference = hitDifference,
				Tolerance = MAX_DISTANCE_TOLERANCE,
			})
		end
	else
		LogService:Debug("WEAPON_HIT", "Server raycast found no hit", {
			Player = player.Name,
			Weapon = hitData.WeaponName,
		})
	end
end

--[[
	Calculates final damage with distance-based falloff

	@param weaponConfig - Weapon configuration table
	@param distance - Distance to target in studs
	@param isHeadshot - Whether this was a headshot
	@return Final damage value
]]
function WeaponHitService:CalculateDamage(weaponConfig: any, distance: number, isHeadshot: boolean): number
	if not weaponConfig.Damage then
		return 0
	end

	-- Base damage
	local baseDamage = isHeadshot and weaponConfig.Damage.HeadshotDamage or weaponConfig.Damage.BodyDamage

	-- No falloff for melee weapons or if no range specified
	local minRange = weaponConfig.Damage.MinRange
	local maxRange = weaponConfig.Damage.MaxRange
	local minMultiplier = weaponConfig.Damage.MinDamageMultiplier

	if not minRange or not maxRange or not minMultiplier then
		return baseDamage
	end

	-- No falloff within min range
	if distance <= minRange then
		return baseDamage
	end

	-- Calculate falloff
	local falloffRange = maxRange - minRange
	local falloffDistance = math.min(distance - minRange, falloffRange)
	local falloffProgress = falloffDistance / falloffRange

	-- Linear interpolation for damage falloff
	local falloffMultiplier = 1 - (falloffProgress * (1 - minMultiplier))

	return math.floor(baseDamage * falloffMultiplier)
end

--[[
	Applies damage to a player and broadcasts to all clients

	@param targetPlayer - The player receiving damage
	@param damage - Amount of damage to apply
	@param shooterPlayer - The player who dealt the damage
	@param isHeadshot - Whether this was a headshot
	@param hitPartName - Name of the part that was hit
]]
function WeaponHitService:ApplyDamage(
	targetPlayer: Player,
	damage: number,
	shooterPlayer: Player,
	isHeadshot: boolean,
	hitPartName: string
)
	-- TODO: Integrate with health system when implemented
	-- For now, just broadcast the damage event for client-side visual feedback

	LogService:Info("WEAPON_HIT", "Damage applied", {
		Target = targetPlayer.Name,
		Shooter = shooterPlayer.Name,
		Damage = damage,
		Headshot = isHeadshot,
		HitPart = hitPartName,
	})

	-- Broadcast damage to all clients for visual feedback (blood effects, damage numbers, etc.)
	RemoteEvents:FireAllClients("PlayerDamaged", {
		TargetUserId = targetPlayer.UserId,
		ShooterUserId = shooterPlayer.UserId,
		Damage = damage,
		Headshot = isHeadshot,
		HitPart = hitPartName,
		Timestamp = os.clock(),
	})

	-- TODO: When health system is implemented:
	-- local healthService = require(Locations.Modules.Services.HealthService)
	-- healthService:DamagePlayer(targetPlayer, damage, shooterPlayer)
end

return WeaponHitService
