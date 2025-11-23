--[[
	Inspect.lua (Shotgun)

	Handles inspecting the Shotgun weapon.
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
		print("[Shotgun] Cannot inspect - busy")
		return
	end

	print("[Shotgun] Inspecting for player:", player.Name)

	-- TODO: Play inspect animation
	-- TODO: Temporarily disable other actions during inspect

	print("[Shotgun] Inspect complete")
end

return Inspect
