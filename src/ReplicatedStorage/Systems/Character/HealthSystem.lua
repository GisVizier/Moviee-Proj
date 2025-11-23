--!strict
-- HealthSystem.lua
-- Manages player health, damage application, and death handling
-- Server-authoritative health system with client-side tracking

local HealthSystem = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- Check if running on server or client
local isServer = RunService:IsServer()

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local LogService = require(Locations.Modules.Systems.Core.LogService)
local Config = require(Locations.Modules.Config)

-- Only require RemoteEvents on server to avoid circular dependency during client init
local RemoteEvents = nil
if isServer then
	RemoteEvents = require(Locations.Modules.RemoteEvents)
end

-- State tracking (server-side only)
HealthSystem.PlayerHealth = {} -- {[player] = currentHealth}
HealthSystem.PlayerMaxHealth = {} -- {[player] = maxHealth}
HealthSystem.IsPlayerDead = {} -- {[player] = boolean}

--[[
	Initializes the HealthSystem
	Server-side only - sets up event listeners
]]
function HealthSystem:Init()
	if not isServer then
		LogService:Warn("HEALTH", "HealthSystem:Init() called on client - this is server-only")
		return
	end

	LogService:RegisterCategory("HEALTH", "Player health management and damage tracking")

	-- Listen for death events from clients
	RemoteEvents:ConnectServer("PlayerDied", function(player)
		self:OnPlayerDeath(player)
	end)

	LogService:Info("HEALTH", "HealthSystem initialized (server)")
end

--[[
	Sets up health tracking for a player
	Called when a character is spawned

	@param player - The player to setup health for
	@param maxHealth - Maximum health (optional, defaults to config value)
]]
function HealthSystem:SetupPlayer(player: Player, maxHealth: number?)
	if not isServer then
		LogService:Warn("HEALTH", "SetupPlayer called on client - this is server-only")
		return
	end

	maxHealth = maxHealth or Config.Health.Player.MaxHealth

	self.PlayerMaxHealth[player] = maxHealth
	self.PlayerHealth[player] = Config.Health.Player.StartHealth
	self.IsPlayerDead[player] = false

	LogService:Debug("HEALTH", "Player health initialized", {
		Player = player.Name,
		Health = maxHealth,
		MaxHealth = maxHealth,
	})

	-- Broadcast initial health to all clients
	RemoteEvents:FireAllClients("PlayerHealthChanged", {
		Player = player,
		Health = maxHealth,
		MaxHealth = maxHealth,
	})
end

--[[
	Applies damage to a player
	Server-authoritative damage application

	@param player - The player to damage
	@param damage - Amount of damage to apply
	@param attacker - The player who dealt the damage (optional)
	@param isHeadshot - Whether this was a headshot (optional)
	@return boolean - True if player died from this damage
]]
function HealthSystem:DamagePlayer(player: Player, damage: number, attacker: Player?, isHeadshot: boolean?): boolean
	if not isServer then
		LogService:Warn("HEALTH", "DamagePlayer called on client - this is server-only")
		return false
	end

	-- Validate player has health tracking
	if not self.PlayerHealth[player] then
		LogService:Warn("HEALTH", "Player has no health tracking", { Player = player.Name })
		return false
	end

	-- Don't damage dead players
	if self.IsPlayerDead[player] then
		LogService:Debug("HEALTH", "Attempted to damage dead player", { Player = player.Name })
		return false
	end

	-- Apply damage
	local oldHealth = self.PlayerHealth[player]
	local newHealth = math.max(0, oldHealth - damage)
	self.PlayerHealth[player] = newHealth

	LogService:Info("HEALTH", "Player damaged", {
		Player = player.Name,
		Damage = damage,
		OldHealth = oldHealth,
		NewHealth = newHealth,
		Attacker = attacker and attacker.Name or "None",
		Headshot = isHeadshot or false,
	})

	-- Broadcast health change to all clients
	RemoteEvents:FireAllClients("PlayerHealthChanged", {
		Player = player,
		Health = newHealth,
		MaxHealth = self.PlayerMaxHealth[player],
		Damage = damage,
		Attacker = attacker,
		Headshot = isHeadshot or false,
	})

	-- Check if player died
	if newHealth <= 0 then
		self:KillPlayer(player, attacker)
		return true
	end

	return false
end

--[[
	Heals a player

	@param player - The player to heal
	@param amount - Amount of health to restore
]]
function HealthSystem:HealPlayer(player: Player, amount: number)
	if not isServer then
		LogService:Warn("HEALTH", "HealPlayer called on client - this is server-only")
		return
	end

	-- Validate player has health tracking
	if not self.PlayerHealth[player] then
		LogService:Warn("HEALTH", "Player has no health tracking", { Player = player.Name })
		return
	end

	-- Don't heal dead players
	if self.IsPlayerDead[player] then
		LogService:Debug("HEALTH", "Attempted to heal dead player", { Player = player.Name })
		return
	end

	-- Apply healing
	local oldHealth = self.PlayerHealth[player]
	local maxHealth = self.PlayerMaxHealth[player]
	local newHealth = math.min(maxHealth, oldHealth + amount)
	self.PlayerHealth[player] = newHealth

	LogService:Debug("HEALTH", "Player healed", {
		Player = player.Name,
		Amount = amount,
		OldHealth = oldHealth,
		NewHealth = newHealth,
	})

	-- Broadcast health change to all clients
	RemoteEvents:FireAllClients("PlayerHealthChanged", {
		Player = player,
		Health = newHealth,
		MaxHealth = maxHealth,
	})
end

--[[
	Kills a player instantly

	@param player - The player to kill
	@param killer - The player who killed them (optional)
]]
function HealthSystem:KillPlayer(player: Player, killer: Player?)
	if not isServer then
		LogService:Warn("HEALTH", "KillPlayer called on client - this is server-only")
		return
	end

	-- Validate player has health tracking
	if not self.PlayerHealth[player] then
		LogService:Warn("HEALTH", "Player has no health tracking", { Player = player.Name })
		return
	end

	-- Don't kill already dead players
	if self.IsPlayerDead[player] then
		LogService:Debug("HEALTH", "Attempted to kill already dead player", { Player = player.Name })
		return
	end

	-- Mark as dead
	self.IsPlayerDead[player] = true
	self.PlayerHealth[player] = 0

	LogService:Info("HEALTH", "Player killed", {
		Player = player.Name,
		Killer = killer and killer.Name or "None",
	})

	-- Broadcast death to all clients
	RemoteEvents:FireAllClients("PlayerKilled", {
		Player = player,
		Killer = killer,
	})

	-- Auto-respawn after delay
	task.delay(Config.Health.Player.RespawnDelay, function()
		if player and player.Parent then -- Check player is still in game
			self:RespawnPlayer(player)
		end
	end)
end

--[[
	Handles player death event from client
	Client detects fall death (Y threshold), server validates and processes

	@param player - The player who died
]]
function HealthSystem:OnPlayerDeath(player: Player)
	if not isServer then
		return
	end

	LogService:Debug("HEALTH", "Death event received from client", { Player = player.Name })

	-- Validate player isn't already dead (prevent spam)
	if self.IsPlayerDead[player] then
		LogService:Debug("HEALTH", "Ignoring death event - player already dead", { Player = player.Name })
		return
	end

	-- Kill the player (no killer for fall deaths)
	self:KillPlayer(player, nil)
end

--[[
	Respawns a player with full health

	@param player - The player to respawn
]]
function HealthSystem:RespawnPlayer(player: Player)
	if not isServer then
		LogService:Warn("HEALTH", "RespawnPlayer called on client - this is server-only")
		return
	end

	LogService:Info("HEALTH", "Respawning player", { Player = player.Name })

	-- Reset death state
	self.IsPlayerDead[player] = false

	-- Request character spawn from CharacterService
	local CharacterService = require(Locations.Server.Services.CharacterService)
	CharacterService:SpawnCharacter(player)

	-- Health will be reset automatically in SetupPlayer when character spawns
end

--[[
	Gets a player's current health

	@param player - The player to check
	@return number - Current health (or nil if not tracked)
]]
function HealthSystem:GetHealth(player: Player): number?
	return self.PlayerHealth[player]
end

--[[
	Gets a player's maximum health

	@param player - The player to check
	@return number - Maximum health (or nil if not tracked)
]]
function HealthSystem:GetMaxHealth(player: Player): number?
	return self.PlayerMaxHealth[player]
end

--[[
	Checks if a player is dead

	@param player - The player to check
	@return boolean - True if player is dead
]]
function HealthSystem:IsDead(player: Player): boolean
	return self.IsPlayerDead[player] or false
end

--[[
	Cleans up health tracking for a player
	Called when player leaves or character is removed

	@param player - The player to cleanup
]]
function HealthSystem:CleanupPlayer(player: Player)
	if not isServer then
		return
	end

	self.PlayerHealth[player] = nil
	self.PlayerMaxHealth[player] = nil
	self.IsPlayerDead[player] = nil

	LogService:Debug("HEALTH", "Player health tracking cleaned up", { Player = player.Name })
end

return HealthSystem
