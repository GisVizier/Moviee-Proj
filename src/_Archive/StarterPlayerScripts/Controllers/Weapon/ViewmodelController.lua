local ViewmodelController = {}

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local ViewmodelConfig = require(ReplicatedStorage.Configs.ViewmodelConfig)
local Log = require(Locations.Modules.Systems.Core.LogService)

local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

ViewmodelController.CurrentViewmodel = nil
ViewmodelController.CurrentWeaponName = nil
ViewmodelController.CurrentSkinName = nil
ViewmodelController.Config = nil
ViewmodelController.IsADS = false
ViewmodelController.ADSAlpha = 0
ViewmodelController.RenderConnection = nil

ViewmodelController.ViewmodelEffects = nil
ViewmodelController.ViewmodelAnimator = nil
ViewmodelController.ViewmodelAppearance = nil
ViewmodelController.ArmReplicator = nil

ViewmodelController.BaseFOV = ViewmodelConfig.Global.DefaultFOV
ViewmodelController.CurrentFOV = ViewmodelConfig.Global.DefaultFOV

-- Smooth position lerping for fluid movement
ViewmodelController.CurrentViewmodelCFrame = nil -- Tracks the current smoothed CFrame
ViewmodelController.PositionLerpSpeed = 25 -- How fast the viewmodel follows the target (higher = snappier)

function ViewmodelController:Init()
	Log:RegisterCategory("VIEWMODEL", "Viewmodel rendering and management")

	-- Controllers are now organized into subfolders. Systems live under PlayerScripts.Systems.
	local systemsFolder = LocalPlayer:WaitForChild("PlayerScripts"):WaitForChild("Systems")
	local viewmodelFolder = systemsFolder:WaitForChild("Viewmodel")

	self.ViewmodelEffects = require(viewmodelFolder:WaitForChild("ViewmodelEffects"))
	self.ViewmodelAnimator = require(viewmodelFolder:WaitForChild("ViewmodelAnimator"))
	self.ViewmodelAppearance = require(viewmodelFolder:WaitForChild("ViewmodelAppearance"))
	self.ArmReplicator = require(viewmodelFolder:WaitForChild("ArmReplicator"))

	self.ViewmodelEffects:Init(self)
	self.ViewmodelAnimator:Init(self)
	self.ViewmodelAppearance:Init()
	self.ArmReplicator:Init()

	self:SetupADSInput()

	Log:Info("VIEWMODEL", "ViewmodelController initialized")
end

function ViewmodelController:SetupADSInput()
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end

		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:SetADS(true)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton2 then
			self:SetADS(false)
		end
	end)
end

function ViewmodelController:SetADS(enabled)
	if not self.CurrentViewmodel or not self.Config then
		return
	end

	self.IsADS = enabled

	if enabled then
		self.ViewmodelAnimator:PlayAnimation("ADS")
	else
		self.ViewmodelAnimator:StopAnimation("ADS")
	end

	Log:Debug("VIEWMODEL", "ADS state changed", { IsADS = enabled })
end

function ViewmodelController:GetADSAlpha()
	return self.ADSAlpha
end

function ViewmodelController:CreateViewmodel(weaponName, skinName)
	if self.CurrentViewmodel then
		self:DestroyViewmodel()
	end

	local config = ViewmodelConfig:GetResolvedConfig(weaponName, skinName)
	if not config then
		Log:Error("VIEWMODEL", "No config found for weapon", { Weapon = weaponName, Skin = skinName })
		return nil
	end

	local modelPath = config.ModelPath
	local viewmodelsFolder = ReplicatedFirst:FindFirstChild("ViewModels")
	if not viewmodelsFolder then
		Log:Error("VIEWMODEL", "ViewModels folder not found in ReplicatedFirst")
		return nil
	end

	local pathParts = string.split(modelPath, "/")
	local currentFolder = viewmodelsFolder

	for i = 1, #pathParts - 1 do
		currentFolder = currentFolder:FindFirstChild(pathParts[i])
		if not currentFolder then
			Log:Error("VIEWMODEL", "Viewmodel folder not found", { Path = modelPath })
			return nil
		end
	end

	local modelName = pathParts[#pathParts]
	local viewmodelTemplate = currentFolder:FindFirstChild(modelName)

	if not viewmodelTemplate then
		Log:Error("VIEWMODEL", "Viewmodel model not found", { Path = modelPath, ModelName = modelName })
		return nil
	end

	local viewmodel = viewmodelTemplate:Clone()

	local humanoid = viewmodel:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:Destroy()
	end

	local animController = viewmodel:FindFirstChildOfClass("AnimationController")
	if not animController then
		animController = Instance.new("AnimationController")
		animController.Parent = viewmodel
	end

	self.ViewmodelAppearance:ApplyPlayerAppearance(viewmodel, LocalPlayer)

	viewmodel.Parent = Camera

	-- Add highlight to viewmodel if enabled
	local highlightConfig = ViewmodelConfig.Highlight
	if highlightConfig and highlightConfig.Enabled then
		local highlight = Instance.new("Highlight")
		highlight.Name = "ViewmodelHighlight"
		highlight.FillColor = highlightConfig.FillColor
		highlight.FillTransparency = highlightConfig.FillTransparency
		highlight.OutlineColor = highlightConfig.OutlineColor
		highlight.OutlineTransparency = highlightConfig.OutlineTransparency
		highlight.DepthMode = highlightConfig.DepthMode
		highlight.Parent = viewmodel
	end

	self.CurrentViewmodel = viewmodel
	self.CurrentWeaponName = weaponName
	self.CurrentSkinName = skinName
	self.Config = config
	self.IsADS = false
	self.ADSAlpha = 0
	self.CurrentViewmodelCFrame = nil -- Reset smooth lerp tracking

	self.ViewmodelEffects:Reset()
	self.ViewmodelAnimator:SetupAnimations(viewmodel, config)

	self:StartRenderLoop()

	Log:Info("VIEWMODEL", "Viewmodel created", {
		Weapon = weaponName,
		Skin = skinName or "Default",
		Weight = config.Weight,
	})

	return viewmodel
end

function ViewmodelController:DestroyViewmodel()
	self:StopRenderLoop()

	if self.CurrentViewmodel then
		self.ViewmodelAnimator:StopAllAnimations()
		self.CurrentViewmodel:Destroy()
		self.CurrentViewmodel = nil
	end

	self.CurrentWeaponName = nil
	self.CurrentSkinName = nil
	self.Config = nil
	self.IsADS = false
	self.ADSAlpha = 0
	self.CurrentViewmodelCFrame = nil -- Reset smooth lerp tracking

	Camera.FieldOfView = self.BaseFOV

	Log:Info("VIEWMODEL", "Viewmodel destroyed")
end

function ViewmodelController:StartRenderLoop()
	if self.RenderConnection then
		return
	end

	self.RenderConnection = RunService.RenderStepped:Connect(function(deltaTime)
		self:UpdateViewmodel(deltaTime)
	end)
end

function ViewmodelController:StopRenderLoop()
	if self.RenderConnection then
		self.RenderConnection:Disconnect()
		self.RenderConnection = nil
	end
end

function ViewmodelController:UpdateViewmodel(deltaTime)
	if not self.CurrentViewmodel or not self.CurrentViewmodel.Parent then
		self:StopRenderLoop()
		return
	end

	local config = self.Config
	if not config then
		return
	end

	-- Update FOV smoothly
	local entering = self.IsADS
	local transitionSpeed = ViewmodelConfig:GetADSSpeed(config, entering)
	local targetFOV = self.IsADS and config.ADSFOV or self.BaseFOV
	self.CurrentFOV = self.CurrentFOV + (targetFOV - self.CurrentFOV) * math.min(deltaTime * transitionSpeed, 1)
	Camera.FieldOfView = self.CurrentFOV

	-- Update ADSAlpha for effects dampening
	local targetADS = self.IsADS and 1 or 0
	self.ADSAlpha = self.ADSAlpha + (targetADS - self.ADSAlpha) * math.min(deltaTime * transitionSpeed, 1)

	-- Get effects offset (sway, bob, tilt, etc.)
	local effectsOffset = self.ViewmodelEffects:GetCombinedOffset(deltaTime, self.ADSAlpha, config)

	-- Compute target CFrame using YOUR logic:
	-- camera.CFrame * ViewModel:GetPivot():ToObjectSpace(attachment.WorldCFrame):Inverse() * offset
	local targetCFrame
	local aimAttachment = self:FindAimAttachment()
	local cameraPart = self.CurrentViewmodel:FindFirstChild("Camera")

	if self.IsADS and aimAttachment then
		-- ADS mode: Use Aim attachment
		targetCFrame = Camera.CFrame
			* self.CurrentViewmodel:GetPivot():ToObjectSpace(aimAttachment.WorldCFrame):Inverse()
			* config.ADSOffset
	elseif cameraPart then
		-- Hip-fire mode: Use Camera part
		targetCFrame = Camera.CFrame
			* self.CurrentViewmodel:GetPivot():ToObjectSpace(cameraPart:GetPivot()):Inverse()
			* config.Offset
	else
		Log:Warn("VIEWMODEL", "Camera part not found in viewmodel")
		return
	end

	-- Apply effects offset
	targetCFrame = targetCFrame * effectsOffset

	-- Initialize on first frame
	if not self.CurrentViewmodelCFrame then
		self.CurrentViewmodelCFrame = targetCFrame
	end

	-- Smoothly interpolate from current position toward target (YOUR logic: .67 lerp)
	-- This never snaps - always lerps from where the viewmodel currently is
	self.CurrentViewmodelCFrame = self.CurrentViewmodelCFrame:Lerp(targetCFrame, 0.67)

	-- Apply smoothed CFrame to ViewModel
	self.CurrentViewmodel:PivotTo(self.CurrentViewmodelCFrame)
end

function ViewmodelController:GetCurrentWeight()
	if self.Config then
		return self.Config.Weight or 1.0
	end
	return 1.0
end

function ViewmodelController:GetCurrentViewmodel()
	return self.CurrentViewmodel
end

function ViewmodelController:GetCurrentConfig()
	return self.Config
end

function ViewmodelController:IsViewmodelActive()
	return self.CurrentViewmodel ~= nil
end

--[[
	Find the Aim attachment in the weapon model
	Searches recursively through all descendants
	@return Attachment|nil - The Aim attachment or nil if not found
]]
function ViewmodelController:FindAimAttachment()
	if not self.CurrentViewmodel then
		return nil
	end

	-- First try to find the weapon model by name
	local weaponModel = self.CurrentViewmodel:FindFirstChild(self.CurrentWeaponName)

	-- If not found by name, look for any Model child (excluding arms)
	if not weaponModel then
		for _, child in ipairs(self.CurrentViewmodel:GetChildren()) do
			if child:IsA("Model") and not child.Name:find("Arm") then
				weaponModel = child
				break
			end
		end
	end

	if not weaponModel then
		return nil
	end

	-- Search recursively for the Aim attachment
	-- Check Primary part first (most common location)
	local primaryPart = weaponModel:FindFirstChild("Primary", true)
	if primaryPart then
		local aimAttachment = primaryPart:FindFirstChild("Aim")
		if aimAttachment and aimAttachment:IsA("Attachment") then
			return aimAttachment
		end
	end

	-- If not found in Primary, search all descendants
	for _, descendant in ipairs(weaponModel:GetDescendants()) do
		if descendant:IsA("Attachment") and descendant.Name == "Aim" then
			return descendant
		end
	end

	return nil
end

function ViewmodelController:PlayAnimation(animationName)
	self.ViewmodelAnimator:PlayAnimation(animationName)
end

function ViewmodelController:StopAnimation(animationName)
	self.ViewmodelAnimator:StopAnimation(animationName)
end

return ViewmodelController
