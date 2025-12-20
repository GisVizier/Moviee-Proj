local ClientReplicator = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local RemoteEvents = require(Locations.Modules.RemoteEvents)
local CompressionUtils = require(Locations.Modules.Utils.CompressionUtils)
local CharacterLocations = require(Locations.Modules.Systems.Character.CharacterLocations)
local Log = require(Locations.Modules.Systems.Core.LogService)
local MovementStateManager = require(Locations.Modules.Systems.Movement.MovementStateManager)
local ServiceRegistry = require(Locations.Modules.Utils.ServiceRegistry)

local ReplicationConfig = require(ReplicatedStorage.Configs.ReplicationConfig)

-- State
ClientReplicator.Character = nil
ClientReplicator.PrimaryPart = nil
ClientReplicator.RigHumanoidRootPart = nil
ClientReplicator.RigOffset = CFrame.new() -- Offset from Root to Rig's HumanoidRootPart
ClientReplicator.HumanoidOffset = CFrame.new() -- Offset from Root to Humanoid's HumanoidRootPart
ClientReplicator.IsActive = false

-- Update tracking
ClientReplicator.LastUpdateTime = 0
ClientReplicator.LastSentState = nil
ClientReplicator.SequenceNumber = 0 -- Packet sequence tracking (wraps at 65535)

-- Prediction history (for reconciliation)
ClientReplicator.PredictionHistory = {} -- Array of {Timestamp, Position, Rotation, Velocity, Inputs}
ClientReplicator.MaxHistoryEntries = ReplicationConfig.Prediction.MaxHistoryEntries

-- Reconciliation
ClientReplicator.ServerState = nil -- Last confirmed state from server
ClientReplicator.IsReconciling = false
ClientReplicator.ReconciliationStart = 0

-- Performance tracking
ClientReplicator.PacketsSentPerSecond = 0
ClientReplicator.UpdatesSkippedPerSecond = 0
ClientReplicator.TotalPacketsSent = 0 -- Track for packet loss calculation

-- Connection
ClientReplicator.UpdateConnection = nil

function ClientReplicator:Init()
	Log:RegisterCategory("REPLICATOR_CLIENT", "Client-side character replication and prediction")

	-- Listen for server corrections
	RemoteEvents:ConnectClient("ServerCorrection", function(compressedState)
		self:OnServerCorrection(compressedState)
	end)

	-- DIAGNOSTIC: Verify we're using UnreliableRemoteEvent
	local characterStateEvent = RemoteEvents:GetEvent("CharacterStateUpdate")
	local isUnreliable = characterStateEvent and characterStateEvent:IsA("UnreliableRemoteEvent")

	Log:Info("REPLICATOR_CLIENT", "ClientReplicator initialized", {
		UpdateRate = ReplicationConfig.UpdateRates.ClientToServer .. "Hz",
		PredictionEnabled = ReplicationConfig.Prediction.EnableReconciliation,
		EventType = characterStateEvent and characterStateEvent.ClassName or "NOT_FOUND",
		IsUnreliable = isUnreliable,
	})

	if not isUnreliable then
		Log:Warn("REPLICATOR_CLIENT", "⚠️ CRITICAL: CharacterStateUpdate is NOT UnreliableRemoteEvent!", {
			EventType = characterStateEvent and characterStateEvent.ClassName or "NOT_FOUND",
			ExpectedType = "UnreliableRemoteEvent",
			Impact = "You will experience ~24% packet loss from Roblox throttling at 60Hz",
		})
	end
end

function ClientReplicator:Start(character, primaryPart)
	if self.IsActive then
		self:Stop()
	end

	self.Character = character
	self.PrimaryPart = primaryPart
	self.RigHumanoidRootPart = CharacterLocations:GetRigHumanoidRootPart(character)
	self.IsActive = true
	self.LastUpdateTime = 0
	self.LastSentState = nil
	self.SequenceNumber = 0 -- Reset sequence for new character
	self.PredictionHistory = {}

	-- Calculate offsets from character template for proper positioning
	self:CalculateOffsets()

	-- Start update loop
	local updateInterval = 1 / ReplicationConfig.UpdateRates.ClientToServer
	self.UpdateConnection = RunService.Heartbeat:Connect(function()
		local currentTime = tick()
		if currentTime - self.LastUpdateTime >= updateInterval then
			self:SendStateUpdate()
			self.LastUpdateTime = currentTime
		end

		-- Sync Rig's HumanoidRootPart to Root part every frame
		self:SyncRigHumanoidRootPart()
	end)

	Log:Info("REPLICATOR_CLIENT", "Started replication for character", {
		Character = character.Name,
		UpdateInterval = math.floor(updateInterval * 1000) .. "ms",
		HasRigHumanoidRootPart = self.RigHumanoidRootPart ~= nil,
	})
end

function ClientReplicator:Stop()
	if self.UpdateConnection then
		self.UpdateConnection:Disconnect()
		self.UpdateConnection = nil
	end

	self.IsActive = false
	self.Character = nil
	self.PrimaryPart = nil
	self.RigHumanoidRootPart = nil
	self.RigOffset = CFrame.new()
	self.HumanoidOffset = CFrame.new()
	self.SequenceNumber = 0
	self.PredictionHistory = {}

	Log:Info("REPLICATOR_CLIENT", "Stopped replication")
end

function ClientReplicator:CalculateOffsets()
	-- Calculate offsets from character template to maintain proper Y-positioning
	local characterTemplate = ReplicatedStorage:FindFirstChild("CharacterTemplate")
	if not characterTemplate then
		return
	end

	local templateRoot = characterTemplate:FindFirstChild("Root")
	if not templateRoot then
		return
	end

	-- Calculate Rig offset
	local templateRig = characterTemplate:FindFirstChild("Rig")
	local templateRigHRP = templateRig and templateRig:FindFirstChild("HumanoidRootPart")
	if templateRoot and templateRigHRP then
		self.RigOffset = templateRoot.CFrame:Inverse() * templateRigHRP.CFrame
	end

	-- Calculate Humanoid offset (now directly in character, not in Humanoid model)
	local templateHumanoidHRP = characterTemplate:FindFirstChild("HumanoidRootPart")
	if templateRoot and templateHumanoidHRP then
		self.HumanoidOffset = templateRoot.CFrame:Inverse() * templateHumanoidHRP.CFrame
	end
end

function ClientReplicator:SyncRigHumanoidRootPart()
	-- Sync both Rig and Humanoid models to follow Root part's CFrame every frame using BulkMoveTo
	if not self.Character or not self.PrimaryPart then
		return
	end

	if not self.PrimaryPart.Parent then
		return
	end

	-- CRITICAL: Skip Rig sync if ragdoll is active
	-- This allows the ragdoll physics to take over without BulkMoveTo overriding positions
	local isRagdolled = self.Character:GetAttribute("RagdollActive")
	if isRagdolled then
		-- Still sync Humanoid parts for voice chat, but skip Rig
		local parts = {}
		local cframes = {}
		local rootCFrame = self.PrimaryPart.CFrame

		-- Collect Humanoid parts (now direct children of character)
		local humanoidRootPart = self.Character:FindFirstChild("HumanoidRootPart")
		local humanoidHead = CharacterLocations:GetHumanoidHead(self.Character)

		if humanoidRootPart then
			if not humanoidRootPart.Massless then
				humanoidRootPart.Massless = true
			end
			if not humanoidRootPart.Anchored then
				humanoidRootPart.Anchored = true
			end

			table.insert(parts, humanoidRootPart)
			table.insert(cframes, rootCFrame * self.HumanoidOffset)
		end

		if humanoidHead then
			if not humanoidHead.Massless then
				humanoidHead.Massless = true
			end
			if not humanoidHead.Anchored then
				humanoidHead.Anchored = true
			end

			-- Calculate Head offset from template
			local characterTemplate = ReplicatedStorage:FindFirstChild("CharacterTemplate")
			local templateRoot = characterTemplate and characterTemplate:FindFirstChild("Root")
			local templateHead = characterTemplate and characterTemplate:FindFirstChild("Head")
			local headOffset = self.HumanoidOffset -- Default offset

			if templateRoot and templateHead then
				headOffset = templateRoot.CFrame:Inverse() * templateHead.CFrame
			end

			table.insert(parts, humanoidHead)
			table.insert(cframes, rootCFrame * headOffset)
		end

		if #parts > 0 then
			workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end

		return -- Skip Rig sync
	end

	local parts = {}
	local cframes = {}
	local rootCFrame = self.PrimaryPart.CFrame

	-- Collect all Rig parts with proper offset
	local rig = CharacterLocations:GetRig(self.Character)
	if rig then
		for _, part in pairs(rig:GetDescendants()) do
			if part:IsA("BasePart") then
				table.insert(parts, part)
				table.insert(cframes, rootCFrame * self.RigOffset)
			end
		end
	end

	-- Collect Humanoid parts (now direct children of character)
	local humanoidRootPart = self.Character:FindFirstChild("HumanoidRootPart")
	local humanoidHead = CharacterLocations:GetHumanoidHead(self.Character)

	if humanoidRootPart then
		-- Ensure parts are massless and anchored to prevent physics interference
		if not humanoidRootPart.Massless then
			humanoidRootPart.Massless = true
		end
		if not humanoidRootPart.Anchored then
			humanoidRootPart.Anchored = true
		end

		table.insert(parts, humanoidRootPart)
		table.insert(cframes, rootCFrame * self.HumanoidOffset)
	end

	if humanoidHead then
		-- Ensure parts are massless and anchored to prevent physics interference
		if not humanoidHead.Massless then
			humanoidHead.Massless = true
		end
		if not humanoidHead.Anchored then
			humanoidHead.Anchored = true
		end

		-- Calculate Head offset from template
		local characterTemplate = ReplicatedStorage:FindFirstChild("CharacterTemplate")
		local templateRoot = characterTemplate and characterTemplate:FindFirstChild("Root")
		local templateHead = characterTemplate and characterTemplate:FindFirstChild("Head")
		local headOffset = self.HumanoidOffset -- Default offset

		if templateRoot and templateHead then
			headOffset = templateRoot.CFrame:Inverse() * templateHead.CFrame
		end

		table.insert(parts, humanoidHead)
		table.insert(cframes, rootCFrame * headOffset)
	end

	-- Use BulkMoveTo to sync both Rig and Humanoid models to Root position (no physics connection needed)
	-- This keeps both models completely separate from Root, eliminating Humanoid mass interference
	-- BulkMoveTo expects two separate arrays: parts and cframes
	-- Use FireCFrameChanged but set parts to massless/anchored to prevent physics interference
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function ClientReplicator:SendStateUpdate()
	if not self.IsActive or not self.Character or not self.PrimaryPart then
		return
	end

	-- Capture current state
	local position = self.PrimaryPart.Position
	local rotation = self.PrimaryPart.CFrame
	local velocity = self.PrimaryPart.AssemblyLinearVelocity
	local timestamp = tick()

	-- Get grounded state from MovementStateManager
	local isGrounded = MovementStateManager:GetIsGrounded()

	-- Get current animation ID from AnimationController
	local animationController = ServiceRegistry:GetController("AnimationController")
	local animationId = animationController and animationController:GetCurrentAnimationId() or 1 -- Default to IdleStanding

	-- Get rig tilt from RigRotationUtils
	local RigRotationUtils = require(Locations.Modules.Systems.Character.RigRotationUtils)
	local rigTilt = RigRotationUtils:GetCurrentTilt(self.Character) or 0

	-- Check if we should send update (delta compression)
	if ReplicationConfig.Compression.UseDeltaCompression and self.LastSentState then
		local shouldSendPosition = CompressionUtils:ShouldSendPositionUpdate(self.LastSentState.Position, position)
		local shouldSendRotation = CompressionUtils:ShouldSendRotationUpdate(self.LastSentState.Rotation, rotation)
		local shouldSendVelocity = CompressionUtils:ShouldSendVelocityUpdate(self.LastSentState.Velocity, velocity)
		local shouldSendGrounded = (self.LastSentState.IsGrounded ~= isGrounded)
		local shouldSendAnimation = (self.LastSentState.AnimationId ~= animationId)
		local shouldSendRigTilt = math.abs((self.LastSentState.RigTilt or 0) - rigTilt) > 1 -- Only send if changed by >1 degree

		if
			not shouldSendPosition
			and not shouldSendRotation
			and not shouldSendVelocity
			and not shouldSendGrounded
			and not shouldSendAnimation
			and not shouldSendRigTilt
		then
			self.UpdatesSkippedPerSecond = self.UpdatesSkippedPerSecond + 1
			return -- No significant change, skip update
		end
	end

	-- Increment sequence number (wraps at 65535)
	self.SequenceNumber = (self.SequenceNumber + 1) % 65536

	-- Compress state (now includes isGrounded, animationId, rigTilt, and sequenceNumber)
	local compressedState = CompressionUtils:CompressState(
		position,
		rotation,
		velocity,
		timestamp,
		isGrounded,
		animationId,
		rigTilt,
		self.SequenceNumber
	)

	-- Send to server
	RemoteEvents:FireServer("CharacterStateUpdate", compressedState)
	self.PacketsSentPerSecond = self.PacketsSentPerSecond + 1
	self.TotalPacketsSent = self.TotalPacketsSent + 1

	-- Store for delta comparison
	self.LastSentState = {
		Position = position,
		Rotation = rotation,
		Velocity = velocity,
		Timestamp = timestamp,
		IsGrounded = isGrounded,
		AnimationId = animationId,
		RigTilt = rigTilt,
	}

	-- Store in prediction history
	if ReplicationConfig.Prediction.EnableReconciliation then
		self:AddToPredictionHistory(timestamp, position, rotation, velocity)
	end

	if ReplicationConfig.Debug.LogClientUpdates then
		Log:Debug("REPLICATOR_CLIENT", "Sent state update", {
			Position = position,
			Timestamp = timestamp,
			IsGrounded = isGrounded,
			AnimationId = animationId,
		})
	end
end

function ClientReplicator:AddToPredictionHistory(timestamp, position, rotation, velocity)
	table.insert(self.PredictionHistory, {
		Timestamp = timestamp,
		Position = position,
		Rotation = rotation,
		Velocity = velocity,
	})

	-- Limit history size
	while #self.PredictionHistory > self.MaxHistoryEntries do
		table.remove(self.PredictionHistory, 1)
	end

	-- Remove old entries outside max duration
	local maxAge = ReplicationConfig.Prediction.MaxHistoryDuration
	local cutoffTime = timestamp - maxAge
	for i = #self.PredictionHistory, 1, -1 do
		if self.PredictionHistory[i].Timestamp < cutoffTime then
			table.remove(self.PredictionHistory, i)
		else
			break -- History is sorted, so we can stop
		end
	end
end

function ClientReplicator:OnServerCorrection(compressedState)
	if not ReplicationConfig.Prediction.EnableReconciliation then
		return
	end

	-- Decompress server state
	local serverState = CompressionUtils:DecompressState(compressedState)
	self.ServerState = serverState

	-- Calculate error
	if not self.PrimaryPart then
		return
	end

	local positionError = (serverState.Position - self.PrimaryPart.Position).Magnitude

	if positionError < ReplicationConfig.Prediction.ReconciliationThreshold then
		-- Error is small enough to ignore
		return
	end

	if ReplicationConfig.Debug.LogReconciliation then
		Log:Warn("REPLICATOR_CLIENT", "Server correction received", {
			Error = math.floor(positionError * 100) / 100,
			ServerPos = serverState.Position,
			ClientPos = self.PrimaryPart.Position,
		})
	end

	-- Apply reconciliation
	if ReplicationConfig.Prediction.ReconciliationMode == "Snap" then
		-- Instant snap to server position
		self.PrimaryPart.CFrame = CFrame.new(serverState.Position) * serverState.Rotation
		self.PrimaryPart.AssemblyLinearVelocity = serverState.Velocity
	elseif ReplicationConfig.Prediction.ReconciliationMode == "Lerp" then
		-- Smooth lerp to server position
		self.IsReconciling = true
		self.ReconciliationStart = tick()
	end
end

function ClientReplicator:UpdateReconciliation(_deltaTime)
	if not self.IsReconciling or not self.ServerState or not self.PrimaryPart then
		return
	end

	local elapsed = tick() - self.ReconciliationStart
	local duration = ReplicationConfig.Prediction.ReconciliationSpeed

	if elapsed >= duration then
		-- Reconciliation complete
		self.IsReconciling = false
		self.PrimaryPart.CFrame = CFrame.new(self.ServerState.Position) * self.ServerState.Rotation
		self.PrimaryPart.AssemblyLinearVelocity = self.ServerState.Velocity
		return
	end

	-- Lerp toward server state
	local alpha = elapsed / duration
	local currentPos = self.PrimaryPart.Position
	local targetPos = self.ServerState.Position
	local newPos = currentPos:Lerp(targetPos, alpha)

	self.PrimaryPart.CFrame = CFrame.new(newPos) * self.ServerState.Rotation
end

function ClientReplicator:GetPerformanceStats()
	return {
		PacketsSent = self.PacketsSentPerSecond,
		UpdatesSkipped = self.UpdatesSkippedPerSecond,
		HistorySize = #self.PredictionHistory,
		IsReconciling = self.IsReconciling,
		TotalPacketsSent = self.TotalPacketsSent,
	}
end

-- Reset performance counters every second
RunService.Heartbeat:Connect(function()
	local currentTime = tick()
	if not ClientReplicator._lastPerfReset or currentTime - ClientReplicator._lastPerfReset >= 1.0 then
		ClientReplicator.PacketsSentPerSecond = 0
		ClientReplicator.UpdatesSkippedPerSecond = 0
		ClientReplicator._lastPerfReset = currentTime
	end
end)

return ClientReplicator
