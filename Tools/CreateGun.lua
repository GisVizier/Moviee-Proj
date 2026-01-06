--[[
	CreateGun.lua - Gun Template Generator

	Automatically generates all required files for a new gun:
	- Config file in Weapons/Configs/Guns/
	- Action folder with 6 modules in Weapons/Actions/Gun/

	Usage (from VSCode terminal with Lua installed):
		lua Tools/CreateGun.lua GunName

	Example:
		lua Tools/CreateGun.lua AssaultRifle

	Or run directly in Roblox Studio command bar:
		loadstring(game:HttpGet("file:///d:/MovieeProj/Tools/CreateGun.lua"))()
]]

local CREATE_GUN_VERSION = "1.0.0"

-- ============================================================================
-- CONFIGURATION TEMPLATES
-- ============================================================================

local function GetConfigTemplate(gunName)
	return string.format([[local %sConfig = {}

-- =============================================================================
-- WEAPON IDENTIFICATION
-- =============================================================================

%sConfig.WeaponInfo = {
	Name = "%s",
	Type = "Gun",
	DisplayName = "%s",
	Description = "A powerful firearm",
}

-- =============================================================================
-- DAMAGE
-- =============================================================================

%sConfig.Damage = {
	-- Body damage is applied to any hitbox part other than the head
	BodyDamage = 30,

	-- Headshot damage is applied when hitting the head hitbox
	HeadshotDamage = 60,

	-- Damage falloff (optional)
	-- MinRange = 0,           -- Range where damage starts falling off
	-- MaxRange = 500,         -- Range where damage reaches minimum
	-- MinDamageMultiplier = 0.5, -- Minimum damage multiplier at max range
}

-- =============================================================================
-- AMMO & RELOADING
-- =============================================================================

%sConfig.Ammo = {
	-- Magazine capacity
	MagSize = 30,

	-- Starting ammo in reserve
	DefaultReserveAmmo = 90,

	-- Maximum reserve ammo
	MaxReserveAmmo = 150,

	-- Reload time (seconds)
	ReloadTime = 2.0,

	-- Whether reload can be interrupted
	CanInterruptReload = false,

	-- Auto reload when magazine is empty
	AutoReload = true,
}

-- =============================================================================
-- FIRE RATE & BEHAVIOR
-- =============================================================================

%sConfig.FireRate = {
	-- Shots per second (how many times the gun can fire per second)
	ShotsPerSecond = 10,

	-- Fire mode: "Semi" (single shot), "Auto" (hold to shoot), "Burst" (3-round burst)
	FireMode = "Auto",

	-- Burst settings (only used if FireMode = "Burst")
	BurstCount = 3, -- Shots per burst
	BurstDelay = 0.1, -- Delay between shots in a burst (seconds)
}

-- =============================================================================
-- ACCURACY & RECOIL
-- =============================================================================

%sConfig.Accuracy = {
	-- Hip fire spread (degrees)
	HipFireSpread = 2.0,

	-- Aim down sights spread (degrees)
	ADSSpread = 0.3,

	-- Recoil per shot (degrees)
	VerticalRecoil = 5,
	HorizontalRecoil = 2,

	-- Recoil recovery speed (degrees per second)
	RecoilRecovery = 10,
}

-- =============================================================================
-- SHOTGUN MODE (Optional)
-- =============================================================================
-- Uncomment and configure for shotgun-style weapons
-- %sConfig.Shotgun = {
-- 	-- Number of pellets to fire per shot
-- 	PelletCount = 8,
--
-- 	-- Spread angle for pellets (degrees) - pellets randomly spread within this cone
-- 	PelletSpread = 5,
--
-- 	-- NOTE: Damage is automatically divided among pellets
-- 	-- If BodyDamage = 80 and PelletCount = 8, each pellet does 10 damage (80 / 8)
-- 	-- If HeadshotDamage = 160 and PelletCount = 8, each pellet headshot does 20 damage (160 / 8)
-- }

return %sConfig
]], gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName)
end

-- ============================================================================
-- ACTION MODULE TEMPLATES
-- ============================================================================

local function GetInitTemplate(gunName)
	return string.format([[--[[
	%s.lua (Main Module)

	Main weapon module for the %s.
	Provides initialization and any weapon-specific logic.
]]

local %s = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage.Modules.Locations)
local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun)

--[[
	Initialize the %s weapon
	Called when the weapon is first created
	@param weaponInstance table - The weapon instance
]]
function %s.Initialize(weaponInstance)
	-- Set up any %s-specific state or properties
	weaponInstance.State.LastFireTime = 0

	-- Log initialization
	print("[%s] Initialized for player:", weaponInstance.Player.Name)
end

--[[
	Can the %s fire?
	Uses BaseGun logic but can be overridden for %s-specific behavior
	@param weaponInstance table - The weapon instance
	@return boolean - Whether the %s can fire
]]
function %s.CanFire(weaponInstance)
	-- Use base gun logic
	return BaseGun.CanFire(weaponInstance)
end

--[[
	Calculate damage for the %s
	@param weaponInstance table - The weapon instance
	@param distance number - Distance to target
	@param isHeadshot boolean - Whether this is a headshot
	@return number - Calculated damage
]]
function %s.CalculateDamage(weaponInstance, distance, isHeadshot)
	-- Use base gun damage calculation
	return BaseGun.CalculateDamage(weaponInstance, distance, isHeadshot)
end

return %s
]], gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName)
end

local function GetAttackTemplate(gunName)
	return string.format([[--[[
	Attack.lua (%s)

	Handles firing the %s weapon with client-side hitscan.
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
		print("[%s] Cannot fire - conditions not met")

		-- Play dry fire sound if out of ammo
		if state.CurrentAmmo <= 0 then
			-- TODO: Play dry fire sound
			print("[%s] Out of ammo - dry fire")
		end

		return
	end

	-- Check fire rate cooldown
	local currentTime = tick()
	local cooldown = BaseGun.GetFireCooldown(weaponInstance)

	if currentTime - state.LastFireTime < cooldown then
		print("[%s] Cooldown not ready")
		return
	end

	print("[%s] Firing for player:", player.Name)

	-- Set attacking state
	state.IsAttacking = true
	state.LastFireTime = currentTime

	-- Consume ammo
	BaseGun.ConsumeAmmo(weaponInstance, 1)

	-- Perform client-side hitscan raycast
	local camera = workspace.CurrentCamera
	if not camera then
		warn("[%s] No camera found")
		return
	end

	local character = player.Character
	if not character then
		warn("[%s] No character found")
		return
	end

	-- Raycast from camera position in camera look direction
	-- This gives the most accurate representation of where the player is aiming
	local origin = camera.CFrame.Position
	local maxRange = config.Damage.MaxRange or 500
	local direction = camera.CFrame.LookVector * maxRange

	-- Check if this weapon is in shotgun mode
	local isShotgun = config.Shotgun ~= nil
	local pelletCount = isShotgun and config.Shotgun.PelletCount or 1
	local pelletSpread = isShotgun and config.Shotgun.PelletSpread or 0

	-- DEBUG: Print raycast details
	print("[%s] Raycast Origin:", origin)
	print("[%s] Raycast Direction:", direction)
	print("[%s] Raycast Max Range:", maxRange)
	if isShotgun then
		print("[%s] SHOTGUN MODE - Pellets:", pelletCount, "Spread:", pelletSpread)
	end

	-- Perform raycast(s) based on mode
	local raycastResults = {}

	if isShotgun then
		-- Shotgun mode: multiple raycasts with spread
		raycastResults = HitscanSystem:PerformSpreadRaycast(
			origin,
			direction,
			pelletSpread,
			pelletCount,
			character,
			tostring(player.UserId)
		)
	else
		-- Normal mode: single raycast
		local singleResult = HitscanSystem:PerformRaycast(origin, direction, character, tostring(player.UserId))
		if singleResult then
			raycastResults = {singleResult}
		end
	end

	-- DEBUG: Visualize all raycast paths
	for pelletIndex, raycastResult in ipairs(raycastResults) do
		local beamAttachment0 = Instance.new("Attachment")
		local beamAttachment1 = Instance.new("Attachment")
		local beam = Instance.new("Beam")

		beamAttachment0.Parent = workspace.Terrain
		beamAttachment1.Parent = workspace.Terrain
		beamAttachment0.WorldPosition = origin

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
					print("[%s] DEBUG - Pellet", pelletIndex, "HEADSHOT!")
				else
					beam.Color = ColorSequence.new(Color3.new(0, 1, 0)) -- Green = body shot
					print("[%s] DEBUG - Pellet", pelletIndex, "HIT PLAYER BODY!")
				end
			else
				beam.Color = ColorSequence.new(Color3.new(0, 0, 0)) -- Black = wall/object hit
				print("[%s] DEBUG - Pellet", pelletIndex, "Hit wall/object (not a player)")
			end

			print("[%s] DEBUG - Pellet", pelletIndex, "Hit Instance:", raycastResult.Instance:GetFullName())
			print("[%s] DEBUG - Pellet", pelletIndex, "Hit Position:", raycastResult.Position)
			print("[%s] DEBUG - Pellet", pelletIndex, "Distance:", raycastResult.Distance)
		else
			beamAttachment1.WorldPosition = origin + direction
			beam.Color = ColorSequence.new(Color3.new(0, 0, 0)) -- Black = complete miss
			print("[%s] DEBUG - Pellet", pelletIndex, "No hit detected")
		end

		beam.Attachment0 = beamAttachment0
		beam.Attachment1 = beamAttachment1
		beam.Width0 = 0.1
		beam.Width1 = 0.1
		beam.FaceCamera = true
		beam.Transparency = NumberSequence.new(0) -- Start fully opaque
		beam.Parent = workspace.Terrain

		-- Fade out and cleanup after duration
		local fadeOutDuration = 0.5
		local totalDuration = 2

		task.delay(totalDuration - fadeOutDuration, function()
			if beam and beam.Parent then
				local startTime = tick()
				local fadeConnection
				fadeConnection = RunService.RenderStepped:Connect(function()
					local elapsed = tick() - startTime
					local alpha = math.min(elapsed / fadeOutDuration, 1)

					if beam and beam.Parent then
						beam.Transparency = NumberSequence.new(alpha)
					end

					if alpha >= 1 then
						if fadeConnection then
							fadeConnection:Disconnect()
						end
					end
				end)
			end
		end)

		task.delay(totalDuration, function()
			beam:Destroy()
			beamAttachment0:Destroy()
			beamAttachment1:Destroy()
		end)
	end

	-- Prepare hit data to send to server
	local hitData = {
		WeaponType = weaponInstance.WeaponType,
		WeaponName = weaponInstance.WeaponName,
		Origin = origin,
		Direction = direction,
		Timestamp = os.clock(),
		IsShotgun = isShotgun,
		PelletCount = pelletCount,
		Hits = {},
	}

	-- Process all raycast results
	for pelletIndex, raycastResult in ipairs(raycastResults) do
		if raycastResult then
			local hitInfo = {
				HitPosition = raycastResult.Position,
				HitPartName = raycastResult.Instance.Name,
				Distance = raycastResult.Distance,
			}

			-- Check if we hit a player's hitbox (not just a wall/object)
			local isHitboxHit = HitscanSystem:IsHitboxPart(raycastResult.Instance)

			if isHitboxHit then
				-- We hit a player's hitbox - add damage info
				hitInfo.IsHeadshot = HitscanSystem:IsHeadshot(raycastResult.Instance)
				hitInfo.TargetPlayer = HitscanSystem:GetPlayerFromHit(raycastResult.Instance)

				print("[%s] Pellet", pelletIndex, "HIT PLAYER!", {
					Player = hitInfo.TargetPlayer and hitInfo.TargetPlayer.Name or "Unknown",
					Part = raycastResult.Instance.Name,
					Distance = raycastResult.Distance,
					Headshot = hitInfo.IsHeadshot,
				})

				if hitInfo.IsHeadshot then
					print("[%s] Pellet", pelletIndex, "HEADSHOT CONFIRMED!")
				end
			else
				print("[%s] Pellet", pelletIndex, "HIT WALL/OBJECT", {
					Object = raycastResult.Instance:GetFullName(),
					Distance = raycastResult.Distance,
				})
			end

			table.insert(hitData.Hits, hitInfo)
		end
	end

	if #hitData.Hits == 0 then
		print("[%s] All pellets missed")
	end

	-- Send hit data to server for validation and damage application
	RemoteEvents:FireServer("WeaponFired", hitData)

	-- TODO: Play fire animation
	-- TODO: Play fire sound
	-- TODO: Show muzzle flash
	-- TODO: Apply recoil to camera

	print("[%s] Ammo remaining:", state.CurrentAmmo, "/", config.Ammo.MagSize)

	-- Release attacking state after a brief delay (for both Semi and Auto)
	-- This allows the fire rate cooldown to work properly
	task.wait(0.1)
	state.IsAttacking = false

	-- Auto reload if enabled and magazine is empty
	if state.CurrentAmmo <= 0 and config.Ammo.AutoReload and state.ReserveAmmo > 0 then
		print("[%s] Auto-reloading...")
		local WeaponManager = require(Locations.Modules.Weapons.Managers.WeaponManager)
		WeaponManager:ReloadWeapon(player, weaponInstance)
	end
end

return Attack
]], gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName, gunName)
end

local function GetEquipTemplate(gunName)
	return string.format([[--[[
	Equip.lua (%s)

	Handles equipping the %s weapon.
]]

local Equip = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

-- Modules
local Locations = require(ReplicatedStorage.Modules.Locations)

--[[
	Execute the equip action
	@param weaponInstance table - The weapon instance
]]
function Equip.Execute(weaponInstance)
	local player = weaponInstance.Player
	local config = weaponInstance.Config

	print("[%s] Equipping for player:", player.Name)

	-- TODO: Play equip animation
	-- TODO: Spawn weapon model in player's hand
	-- TODO: Play equip sound

	-- Set equipped state
	weaponInstance.State.Equipped = true

	print("[%s] Equipped successfully")
end

return Equip
]], gunName, gunName, gunName, gunName)
end

local function GetUnequipTemplate(gunName)
	return string.format([[--[[
	Unequip.lua (%s)

	Handles unequipping the %s weapon.
]]

local Unequip = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage.Modules.Locations)

--[[
	Execute the unequip action
	@param weaponInstance table - The weapon instance
]]
function Unequip.Execute(weaponInstance)
	local player = weaponInstance.Player
	local config = weaponInstance.Config

	print("[%s] Unequipping for player:", player.Name)

	-- TODO: Play unequip animation
	-- TODO: Remove weapon model from player's hand
	-- TODO: Play unequip sound

	-- Clear equipped state
	weaponInstance.State.Equipped = false

	print("[%s] Unequipped successfully")
end

return Unequip
]], gunName, gunName, gunName, gunName)
end

local function GetReloadTemplate(gunName)
	return string.format([[--[[
	Reload.lua (%s)

	Handles reloading the %s weapon.
]]

local Reload = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage.Modules.Locations)
local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun)

--[[
	Execute the reload action
	@param weaponInstance table - The weapon instance
]]
function Reload.Execute(weaponInstance)
	local player = weaponInstance.Player
	local config = weaponInstance.Config
	local state = weaponInstance.State

	-- Check if can reload
	if not BaseGun.CanReload(weaponInstance) then
		print("[%s] Cannot reload - conditions not met")
		return
	end

	print("[%s] Reloading for player:", player.Name)
	print("[%s] Current ammo:", state.CurrentAmmo, "Reserve:", state.ReserveAmmo)

	-- Set reloading state
	state.IsReloading = true

	-- TODO: Play reload animation
	-- TODO: Play reload sound

	-- Simulate reload time
	task.wait(config.Ammo.ReloadTime)

	-- Perform the reload (transfer ammo from reserve to magazine)
	BaseGun.PerformReload(weaponInstance)

	-- Clear reloading state
	state.IsReloading = false

	print("[%s] Reload complete. Ammo:", state.CurrentAmmo, "/", config.Ammo.MagSize, "Reserve:", state.ReserveAmmo)
end

return Reload
]], gunName, gunName, gunName, gunName, gunName, gunName)
end

local function GetInspectTemplate(gunName)
	return string.format([[--[[
	Inspect.lua (%s)

	Handles inspecting the %s weapon.
]]

local Inspect = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Modules
local Locations = require(ReplicatedStorage.Modules.Locations)

--[[
	Execute the inspect action
	@param weaponInstance table - The weapon instance
]]
function Inspect.Execute(weaponInstance)
	local player = weaponInstance.Player
	local config = weaponInstance.Config
	local state = weaponInstance.State

	-- Cannot inspect while reloading or attacking
	if state.IsReloading or state.IsAttacking then
		print("[%s] Cannot inspect - busy")
		return
	end

	print("[%s] Inspecting for player:", player.Name)

	-- TODO: Play inspect animation
	-- TODO: Temporarily disable other actions during inspect

	print("[%s] Inspect complete")
end

return Inspect
]], gunName, gunName, gunName, gunName, gunName)
end

-- ============================================================================
-- FILE SYSTEM OPERATIONS
-- ============================================================================

local function WriteFile(path, content)
	local file = io.open(path, "w")
	if not file then
		error("Failed to create file: " .. path)
	end
	file:write(content)
	file:close()
	print("✓ Created: " .. path)
end

local function CreateDirectory(path)
	-- Windows mkdir
	os.execute('mkdir "' .. path .. '" 2>nul')
	print("✓ Created directory: " .. path)
end

local function FileExists(path)
	local file = io.open(path, "r")
	if file then
		file:close()
		return true
	end
	return false
end

-- ============================================================================
-- MAIN FUNCTION
-- ============================================================================

local function CreateGun(gunName)
	if not gunName or gunName == "" then
		error("Usage: lua Tools/CreateGun.lua <GunName>")
	end

	print("\n========================================")
	print("Gun Template Generator v" .. CREATE_GUN_VERSION)
	print("========================================")
	print("Creating gun: " .. gunName)
	print("========================================\n")

	-- Determine base path (current working directory should be project root)
	local basePath = "d:\\MovieeProj\\src\\ReplicatedStorage\\Weapons"

	-- Check if base path exists
	if not FileExists(basePath .. "\\Configs\\init.lua") then
		-- Try alternative path (if running from Tools directory)
		basePath = "..\\src\\ReplicatedStorage\\Weapons"
		if not FileExists(basePath .. "\\Configs\\init.lua") then
			error("Could not find Weapons directory. Please run from project root.")
		end
	end

	local configPath = basePath .. "\\Configs\\Guns\\" .. gunName .. ".lua"
	local actionsPath = basePath .. "\\Actions\\Gun\\" .. gunName

	-- Check if gun already exists
	if FileExists(configPath) then
		error("Gun config already exists: " .. configPath)
	end

	if FileExists(actionsPath .. "\\init.lua") then
		error("Gun actions folder already exists: " .. actionsPath)
	end

	print("Creating config file...")
	WriteFile(configPath, GetConfigTemplate(gunName))

	print("\nCreating actions folder...")
	CreateDirectory(actionsPath)

	print("\nCreating action modules...")
	WriteFile(actionsPath .. "\\init.lua", GetInitTemplate(gunName))
	WriteFile(actionsPath .. "\\Attack.lua", GetAttackTemplate(gunName))
	WriteFile(actionsPath .. "\\Equip.lua", GetEquipTemplate(gunName))
	WriteFile(actionsPath .. "\\Unequip.lua", GetUnequipTemplate(gunName))
	WriteFile(actionsPath .. "\\Reload.lua", GetReloadTemplate(gunName))
	WriteFile(actionsPath .. "\\Inspect.lua", GetInspectTemplate(gunName))

	print("\n========================================")
	print("✓ Gun created successfully!")
	print("========================================")
	print("\nCreated files:")
	print("  - " .. configPath)
	print("  - " .. actionsPath .. "\\init.lua")
	print("  - " .. actionsPath .. "\\Attack.lua")
	print("  - " .. actionsPath .. "\\Equip.lua")
	print("  - " .. actionsPath .. "\\Unequip.lua")
	print("  - " .. actionsPath .. "\\Reload.lua")
	print("  - " .. actionsPath .. "\\Inspect.lua")
	print("\nNext steps:")
	print("  1. Edit config in: " .. configPath)
	print("  2. Customize actions in: " .. actionsPath)
	print("  3. The gun will be auto-discovered on next game start!")
	print("\n")
end

-- ============================================================================
-- RUN
-- ============================================================================

-- Get gun name from command line argument
local gunName = arg and arg[1]
if not gunName then
	print("Usage: lua Tools/CreateGun.lua <GunName>")
	print("Example: lua Tools/CreateGun.lua AssaultRifle")
	os.exit(1)
end

local success, err = pcall(CreateGun, gunName)
if not success then
	print("\n❌ Error: " .. tostring(err))
	os.exit(1)
end
