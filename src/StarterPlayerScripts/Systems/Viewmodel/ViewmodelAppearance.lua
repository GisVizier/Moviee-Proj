local ViewmodelAppearance = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local Log = require(Locations.Modules.Systems.Core.LogService)
local RigManager = require(Locations.Modules.Systems.Character.RigManager)

function ViewmodelAppearance:Init()
	Log:Debug("VIEWMODEL", "ViewmodelAppearance initialized")
end

--[[
	Get the player's rig from RigManager
	Falls back to player.Character if rig not found
	@param player Player - The player to get rig for
	@return Model|nil - The player's rig or character
]]
function ViewmodelAppearance:GetPlayerRig(player)
	-- Try to get rig from RigManager first (custom character system)
	local rig = RigManager:GetActiveRig(player)
	if rig then
		return rig
	end

	-- Fallback to player.Character
	return player.Character
end

function ViewmodelAppearance:ApplyPlayerAppearance(viewmodel, player)
	if not viewmodel or not player then
		return
	end

	task.spawn(function()
		self:ApplySkinColor(viewmodel, player)
		self:ApplyShirtTexture(viewmodel, player)
		self:ApplyLayeredClothing(viewmodel, player)
	end)
end

function ViewmodelAppearance:ApplySkinColor(viewmodel, player)
	local rig = self:GetPlayerRig(player)
	if not rig then
		return
	end

	local bodyColors = rig:FindFirstChildOfClass("BodyColors")
	local skinColor = nil

	if bodyColors then
		skinColor = bodyColors.LeftArmColor3
	else
		local humanoid = rig:FindFirstChildOfClass("Humanoid")
		if humanoid then
			local description = humanoid:FindFirstChildOfClass("HumanoidDescription")
			if description then
				skinColor = description.LeftArmColor
			end
		end
	end

	if not skinColor then
		local leftArm = rig:FindFirstChild("Left Arm") or rig:FindFirstChild("LeftUpperArm")
		if leftArm and leftArm:IsA("BasePart") then
			skinColor = leftArm.Color
		end
	end

	if not skinColor then
		skinColor = Color3.fromRGB(255, 204, 153)
	end

	-- Apply to main arms
	local leftArm = viewmodel:FindFirstChild("LeftArm") or viewmodel:FindFirstChild("Left Arm")
	local rightArm = viewmodel:FindFirstChild("RightArm") or viewmodel:FindFirstChild("Right Arm")

	if leftArm and leftArm:IsA("BasePart") then
		leftArm.Color = skinColor
	end

	if rightArm and rightArm:IsA("BasePart") then
		rightArm.Color = skinColor
	end

	-- Apply to Fake arms (used for layered clothing)
	local fakeModel = viewmodel:FindFirstChild("Fake")
	if fakeModel then
		local leftArmWrapped = fakeModel:FindFirstChild("LeftArmWrapped")
		local rightArmWrapped = fakeModel:FindFirstChild("RightArmWrapped")

		if leftArmWrapped and leftArmWrapped:IsA("BasePart") then
			leftArmWrapped.Color = skinColor
		end

		if rightArmWrapped and rightArmWrapped:IsA("BasePart") then
			rightArmWrapped.Color = skinColor
		end
	end

	Log:Debug("VIEWMODEL", "Applied skin color", { Color = tostring(skinColor) })
end

function ViewmodelAppearance:ApplyShirtTexture(viewmodel, player)
	local rig = self:GetPlayerRig(player)
	if not rig then
		return
	end

	local shirt = rig:FindFirstChildOfClass("Shirt")
	if not shirt then
		return
	end

	local shirtTemplate = shirt.ShirtTemplate
	if not shirtTemplate or shirtTemplate == "" then
		return
	end

	-- Apply to main arms
	local leftArm = viewmodel:FindFirstChild("LeftArm") or viewmodel:FindFirstChild("Left Arm")
	local rightArm = viewmodel:FindFirstChild("RightArm") or viewmodel:FindFirstChild("Right Arm")

	if leftArm then
		local shirtDecal = leftArm:FindFirstChild("ShirtTexture")
		if shirtDecal and shirtDecal:IsA("Decal") then
			shirtDecal.Texture = shirtTemplate
		end
	end

	if rightArm then
		local shirtDecal = rightArm:FindFirstChild("ShirtTexture")
		if shirtDecal and shirtDecal:IsA("Decal") then
			shirtDecal.Texture = shirtTemplate
		end
	end

	-- Apply to Fake arms (used for layered clothing)
	local fakeModel = viewmodel:FindFirstChild("Fake")
	if fakeModel then
		local leftArmWrapped = fakeModel:FindFirstChild("LeftArmWrapped")
		local rightArmWrapped = fakeModel:FindFirstChild("RightArmWrapped")

		if leftArmWrapped then
			local shirtDecal = leftArmWrapped:FindFirstChild("ShirtTexture")
			if shirtDecal and shirtDecal:IsA("Decal") then
				shirtDecal.Texture = shirtTemplate
			end
		end

		if rightArmWrapped then
			local shirtDecal = rightArmWrapped:FindFirstChild("ShirtTexture")
			if shirtDecal and shirtDecal:IsA("Decal") then
				shirtDecal.Texture = shirtTemplate
			end
		end
	end

	Log:Debug("VIEWMODEL", "Applied shirt texture", { Template = shirtTemplate })
end

function ViewmodelAppearance:ApplyLayeredClothing(viewmodel, player)
	local fakeModel = viewmodel:FindFirstChild("Fake")
	if not fakeModel then
		return
	end

	local leftArmWrapped = fakeModel:FindFirstChild("LeftArmWrapped")
	local rightArmWrapped = fakeModel:FindFirstChild("RightArmWrapped")

	if not leftArmWrapped and not rightArmWrapped then
		return
	end

	local rig = self:GetPlayerRig(player)
	if not rig then
		return
	end

	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local success, description = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(player.UserId)
	end)

	if not success or not description then
		Log:Debug("VIEWMODEL", "Could not get HumanoidDescription for layered clothing")
		return
	end

	local accessories = {}
	for _, accessory in pairs(rig:GetChildren()) do
		if accessory:IsA("Accessory") then
			local handle = accessory:FindFirstChild("Handle")
			if handle then
				local wrapTarget = handle:FindFirstChildOfClass("WrapTarget")
				if wrapTarget then
					table.insert(accessories, accessory)
				end
			end
		end
	end

	if #accessories == 0 then
		return
	end

	for _, accessory in ipairs(accessories) do
		local handle = accessory:FindFirstChild("Handle")
		if handle then
			local wrapTarget = handle:FindFirstChildOfClass("WrapTarget")
			if wrapTarget then
				local rigidPart = wrapTarget:FindFirstChild("RigidMesh")
				if not rigidPart then
					continue
				end

				if leftArmWrapped then
					self:ApplyAccessoryToWrap(accessory, leftArmWrapped, "LeftArm")
				end

				if rightArmWrapped then
					self:ApplyAccessoryToWrap(accessory, rightArmWrapped, "RightArm")
				end
			end
		end
	end

	Log:Debug("VIEWMODEL", "Applied layered clothing", { AccessoryCount = #accessories })
end

function ViewmodelAppearance:ApplyAccessoryToWrap(accessory, wrapPart, limbName)
	local handle = accessory:FindFirstChild("Handle")
	if not handle then
		return
	end

	local wrapTarget = handle:FindFirstChildOfClass("WrapTarget")
	if not wrapTarget then
		return
	end

	local wrapDeformer = wrapPart:FindFirstChildOfClass("WrapDeformer")
	if not wrapDeformer then
		return
	end

	Log:Debug("VIEWMODEL", "Layered clothing accessory detected", {
		Accessory = accessory.Name,
		Limb = limbName,
	})
end

function ViewmodelAppearance:ClearAppearance(viewmodel)
	local leftArm = viewmodel:FindFirstChild("LeftArm") or viewmodel:FindFirstChild("Left Arm")
	local rightArm = viewmodel:FindFirstChild("RightArm") or viewmodel:FindFirstChild("Right Arm")

	local defaultColor = Color3.fromRGB(255, 204, 153)

	if leftArm and leftArm:IsA("BasePart") then
		leftArm.Color = defaultColor
		local shirtDecal = leftArm:FindFirstChild("ShirtTexture")
		if shirtDecal then
			shirtDecal.Texture = ""
		end
	end

	if rightArm and rightArm:IsA("BasePart") then
		rightArm.Color = defaultColor
		local shirtDecal = rightArm:FindFirstChild("ShirtTexture")
		if shirtDecal then
			shirtDecal.Texture = ""
		end
	end
end

return ViewmodelAppearance
