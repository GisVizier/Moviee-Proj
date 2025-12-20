local RemoteReplicator = {}

-- Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

-- Modules
local Locations = require(ReplicatedStorage:WaitForChild("Modules").Locations)
local RemoteEvents = require(Locations.Modules.RemoteEvents)
local CompressionUtils = require(Locations.Modules.Utils.CompressionUtils)
local CharacterLocations = require(Locations.Modules.Systems.Character.CharacterLocations)
local Log = require(Locations.Modules.Systems.Core.LogService)
local Config = require(Locations.Modules.Config)
local ServiceRegistry = require(Locations.Modules.Utils.ServiceRegistry)

local ReplicationConfig = require(ReplicatedStorage.Configs.ReplicationConfig)

-- State tracking
RemoteReplicator.RemotePlayers = {} -- [UserId] = { Character, SnapshotBuffer = {}, SmoothDirection, HeadOffset, BufferDelay, LastPacketTime, SimulatedPosition, LastIsGrounded, LastAnimationId, LastSequenceNumber, PacketsReceived, PacketsExpected, PacketLossRate }
RemoteReplicator.RenderConnection = nil

-- Performance tracking
RemoteReplicator.InterpolationsPerSecond = 0
RemoteReplicator.StatesReceivedPerSecond = 0
RemoteReplicator.TotalPacketsReceived = 0
RemoteReplicator.TotalPacketsLost = 0
RemoteReplicator.GlobalPacketLossRate = 0

function RemoteReplicator:Init()
	Log:RegisterCategory("REPLICATOR_REMOTE", "Remote player interpolation and rendering")

	-- Cache AnimationController for performance (instead of looking up every animation change)
	self.AnimationController = nil -- Will be cached on first use

	-- Listen for replicated states from server
	RemoteEvents:ConnectClient("CharacterStateReplicated", function(batch)
		self:OnStatesReplicated(batch)
	end)

	-- Start per-frame rendering loop (runs at client's actual framerate)
	self.RenderConnection = RunService.Heartbeat:Connect(function(deltaTime)
		self:ReplicatePlayers(deltaTime)
	end)

	Log:Info("REPLICATOR_REMOTE", "RemoteReplicator initialized (Snapshot interpolation with adaptive jitter buffer)")
end

function RemoteReplicator:OnStatesReplicated(batch)
	local localPlayer = Players.LocalPlayer
	local currentTime = tick()

	for _, entry in ipairs(batch) do
		local userId = entry.UserId
		local compressedState = entry.State

		-- Skip local player's own state
		if localPlayer.UserId == userId then
			continue
		end

		-- Decompress state
		local state = CompressionUtils:DecompressState(compressedState)
		self.StatesReceivedPerSecond = self.StatesReceivedPerSecond + 1
		self.TotalPacketsReceived = self.TotalPacketsReceived + 1

		-- Get or create remote player data
		local remoteData = self.RemotePlayers[userId]
		if not remoteData then
			-- Find player by UserId
			local player = Players:GetPlayerByUserId(userId)
			if not player or not player.Character then
				continue
			end

			-- Calculate offsets from character template (cache for performance)
			local headOffset = nil
			local rigBaseOffset = nil
			local characterTemplate = ReplicatedStorage:FindFirstChild("CharacterTemplate")
			if characterTemplate then
				-- Head offset
				local templateHead = characterTemplate:FindFirstChild("Head")
				local templateHRP = characterTemplate:FindFirstChild("HumanoidRootPart")
				if templateHead and templateHRP then
					headOffset = templateHRP.CFrame:ToObjectSpace(templateHead.CFrame)
				end

				-- Rig base offset (for tilt rotation - cached for performance)
				local templateRoot = characterTemplate:FindFirstChild("Root")
				local templateRig = characterTemplate:FindFirstChild("Rig")
				local templateRigHRP = templateRig and templateRig:FindFirstChild("HumanoidRootPart")
				if templateRoot and templateRigHRP then
					rigBaseOffset = templateRoot.CFrame:Inverse() * templateRigHRP.CFrame
				end
			end

			-- Calculate direction from rotation
			local direction = (state.Rotation * Vector3.new(0, 0, -1)).Unit

			remoteData = {
				Player = player,
				Character = player.Character,
				SnapshotBuffer = {}, -- Buffer of recent snapshots
				SmoothDirection = direction,
				HeadOffset = headOffset,
				RigBaseOffset = rigBaseOffset, -- Cached for performance
				BufferDelay = ReplicationConfig.Interpolation.InterpolationDelay, -- Start with configured delay
				LastPacketTime = currentTime,
				SimulatedPosition = state.Position, -- Continuous simulation position
				LastSequenceNumber = state.SequenceNumber, -- Track packet order
				PacketsReceived = 1, -- First packet
				PacketsExpected = 1,
				PacketLossRate = 0, -- Start with 0% loss
				PacketLossResetTime = currentTime, -- Reset loss calculation every minute
			}
			self.RemotePlayers[userId] = remoteData

			-- Set initial position
			if player.Character.PrimaryPart then
				player.Character.PrimaryPart.CFrame = CFrame.new(state.Position) * state.Rotation

				-- Anchor the Root part so we have full control (no physics interference)
				player.Character.PrimaryPart.Anchored = true

				-- Set initial head position (Head now directly in character)
				if headOffset then
					local head = player.Character:FindFirstChild("Head")
					if head and head.Anchored then
						head.CFrame = player.Character.PrimaryPart.CFrame * headOffset
					end
				end

				-- Disable physics constraints (we're manually setting CFrame)
				local alignOrientation = player.Character.PrimaryPart:FindFirstChild("AlignOrientation")
				if alignOrientation then
					alignOrientation.Enabled = false
				end

				local vectorForce = player.Character.PrimaryPart:FindFirstChild("VectorForce")
				if vectorForce then
					vectorForce.Enabled = false
				end

				-- Cache frequently accessed parts for performance
				if headOffset then
					remoteData.Head = player.Character:FindFirstChild("Head")
				end
			end

			if ReplicationConfig.Debug.LogInterpolation then
				Log:Debug("REPLICATOR_REMOTE", "Registered remote player", {
					Player = player.Name,
					Position = state.Position,
				})
			end
		else
			-- Existing player - detect packet loss using sequence numbers
			local lastSeq = remoteData.LastSequenceNumber
			local currentSeq = state.SequenceNumber

			-- Reset packet loss statistics every 10 seconds to prevent accumulation
			if currentTime - (remoteData.PacketLossResetTime or 0) > 10.0 then
				remoteData.PacketsReceived = 0
				remoteData.PacketsExpected = 0
				remoteData.PacketLossResetTime = currentTime
			end

			-- Calculate sequence gap (handle wrap-around at 65535)
			local sequenceGap
			if currentSeq >= lastSeq then
				sequenceGap = currentSeq - lastSeq
			else
				-- Sequence wrapped around (65535 -> 0)
				sequenceGap = (65536 - lastSeq) + currentSeq
			end

			-- Track packet loss
			-- sequenceGap represents how many sequence numbers passed since last packet
			-- sequenceGap = 1 means sequential (no loss)
			-- sequenceGap = 5 means 4 packets were lost (sequences between lastSeq and currentSeq)
			if sequenceGap > 1 then
				local packetsLost = sequenceGap - 1
				-- We EXPECTED sequenceGap packets to arrive, but only RECEIVED 1
				remoteData.PacketsExpected = remoteData.PacketsExpected + sequenceGap
				remoteData.PacketsReceived = remoteData.PacketsReceived + 1
				self.TotalPacketsLost = self.TotalPacketsLost + packetsLost

				-- Calculate rolling packet loss rate
				if remoteData.PacketsExpected > 0 then
					local lossRate = (remoteData.PacketsExpected - remoteData.PacketsReceived)
						/ remoteData.PacketsExpected
					remoteData.PacketLossRate = lossRate
				end

				if ReplicationConfig.Debug.LogInterpolation then
					Log:Warn("REPLICATOR_REMOTE", "Packet loss detected", {
						Player = remoteData.Player.Name,
						PacketsLost = packetsLost,
						ExpectedSeq = lastSeq + 1,
						ReceivedSeq = currentSeq,
						SequenceGap = sequenceGap,
						LossRate = string.format("%.1f%%", (remoteData.PacketLossRate or 0) * 100),
					})
				end
			elseif sequenceGap == 1 then
				-- Normal sequential packet (no loss)
				remoteData.PacketsExpected = remoteData.PacketsExpected + 1
				remoteData.PacketsReceived = remoteData.PacketsReceived + 1

				-- Recalculate loss rate
				if remoteData.PacketsExpected > 0 then
					local lossRate = (remoteData.PacketsExpected - remoteData.PacketsReceived)
						/ remoteData.PacketsExpected
					remoteData.PacketLossRate = lossRate
				end
			elseif sequenceGap == 0 then
				-- Duplicate packet (same sequence number) - ignore for loss calculation
				if ReplicationConfig.Debug.LogInterpolation then
					Log:Debug("REPLICATOR_REMOTE", "Duplicate sequence number", {
						SequenceNumber = currentSeq,
					})
				end
			end

			remoteData.LastSequenceNumber = currentSeq
		end

		-- Add snapshot to buffer
		self:AddSnapshotToBuffer(remoteData, state, currentTime)
	end
end

-- Add a new snapshot to the player's buffer
function RemoteReplicator:AddSnapshotToBuffer(remoteData, state, receiveTime)
	local buffer = remoteData.SnapshotBuffer

	-- Create snapshot entry
	local snapshot = {
		Position = state.Position,
		Rotation = state.Rotation,
		Velocity = state.Velocity,
		ServerTimestamp = state.Timestamp,
		ReceiveTime = receiveTime,
		IsGrounded = state.IsGrounded,
		AnimationId = state.AnimationId,
		RigTilt = state.RigTilt,
		SequenceNumber = state.SequenceNumber,
	}

	-- Check for duplicate sequence numbers (out-of-order/duplicate packets)
	-- This can happen if packets arrive out of order due to network routing
	for i = #buffer, 1, -1 do
		if buffer[i].SequenceNumber == snapshot.SequenceNumber then
			-- Duplicate packet - ignore it
			if ReplicationConfig.Debug.LogInterpolation then
				Log:Debug("REPLICATOR_REMOTE", "Duplicate packet ignored", {
					SequenceNumber = snapshot.SequenceNumber,
				})
			end
			return
		end
	end

	-- Insert in chronological order (should already be in order, but safety check)
	table.insert(buffer, snapshot)

	-- Remove old snapshots (keep last 10 for safety)
	local maxSnapshots = 10
	while #buffer > maxSnapshots do
		table.remove(buffer, 1)
	end

	-- Update packet timing for adaptive buffer with hysteresis
	local timeSinceLastPacket = receiveTime - remoteData.LastPacketTime
	remoteData.LastPacketTime = receiveTime

	-- Initialize adjustment tracking if needed
	if not remoteData.BufferAdjustmentCount then
		remoteData.BufferAdjustmentCount = 0
		remoteData.LastBufferAdjustmentDirection = 0 -- 1 = increase, -1 = decrease, 0 = none
	end

	-- Adaptive buffer sizing with hysteresis to prevent oscillation
	-- NOW ALSO considers packet loss rate for more aggressive buffering
	local minAdjustmentInterval = 5 -- Require 5 consecutive samples before changing direction

	-- Only adjust buffer if we have enough snapshots to work with
	if #buffer < 3 then
		-- Not enough data yet, keep current buffer
		return
	end

	-- Calculate adaptive thresholds based on packet loss rate
	local packetLossRate = remoteData.PacketLossRate or 0
	local highLossThreshold = 0.05 -- 5% packet loss is considered high
	local moderateLossThreshold = 0.02 -- 2% packet loss is moderate

	-- Adjust time thresholds based on packet loss
	local slowPacketThreshold = 0.06 -- Default: more than 60ms between packets
	local fastPacketThreshold = 0.025 -- Default: less than 25ms between packets

	if packetLossRate > highLossThreshold then
		-- High packet loss - be more aggressive with buffering
		slowPacketThreshold = 0.04 -- Increase buffer even at 40ms gaps
		fastPacketThreshold = 0.015 -- Be more conservative about reducing buffer
	elseif packetLossRate > moderateLossThreshold then
		-- Moderate packet loss - slightly more conservative
		slowPacketThreshold = 0.05
		fastPacketThreshold = 0.02
	end

	if timeSinceLastPacket > slowPacketThreshold then -- Slow packets (packet loss/lag)
		-- Want to increase buffer
		if remoteData.LastBufferAdjustmentDirection ~= 1 then
			remoteData.BufferAdjustmentCount = 0 -- Reset count when changing direction
		end
		remoteData.BufferAdjustmentCount = remoteData.BufferAdjustmentCount + 1

		if remoteData.BufferAdjustmentCount >= minAdjustmentInterval then
			-- Smooth buffer adjustment to prevent sudden target position shifts
			-- Increase more aggressively with higher packet loss
			local increaseAmount = 0.005 + (packetLossRate * 0.02) -- Base 5ms + up to 20ms for high loss
			local targetDelay = math.min(
				remoteData.BufferDelay + increaseAmount,
				ReplicationConfig.Interpolation.MaxExtrapolationTime
					+ ReplicationConfig.Interpolation.InterpolationDelay
			)
			-- Lerp to target delay over time instead of instant change (prevents jitter)
			remoteData.BufferDelay = remoteData.BufferDelay + (targetDelay - remoteData.BufferDelay) * 0.1
			remoteData.LastBufferAdjustmentDirection = 1
			remoteData.BufferAdjustmentCount = 0
		end
	elseif timeSinceLastPacket < fastPacketThreshold and #buffer > 5 then -- Very fast packets and healthy buffer
		-- Want to decrease buffer (but only if packet loss is low)
		if packetLossRate < moderateLossThreshold then
			if remoteData.LastBufferAdjustmentDirection ~= -1 then
				remoteData.BufferAdjustmentCount = 0 -- Reset count when changing direction
			end
			remoteData.BufferAdjustmentCount = remoteData.BufferAdjustmentCount + 1

			if remoteData.BufferAdjustmentCount >= minAdjustmentInterval then
				-- Smooth buffer adjustment to prevent sudden target position shifts
				local targetDelay = math.max(
					remoteData.BufferDelay - 0.003, -- Decrease by 3ms
					ReplicationConfig.Interpolation.InterpolationDelay
				)
				-- Lerp to target delay over time instead of instant change (prevents jitter)
				remoteData.BufferDelay = remoteData.BufferDelay + (targetDelay - remoteData.BufferDelay) * 0.1
				remoteData.LastBufferAdjustmentDirection = -1
				remoteData.BufferAdjustmentCount = 0
			end
		end
	else
		-- Stable range - reset adjustment tracking
		remoteData.BufferAdjustmentCount = 0
		remoteData.LastBufferAdjustmentDirection = 0
	end

	if ReplicationConfig.Debug.LogInterpolation then
		Log:Debug("REPLICATOR_REMOTE", "Snapshot added to buffer", {
			BufferSize = #buffer,
			BufferDelay = remoteData.BufferDelay,
			TimeSinceLastPacket = timeSinceLastPacket,
		})
	end
end

function RemoteReplicator:ReplicatePlayers(dt)
	local currentTime = tick()

	-- Clamp delta time to prevent jitter from frame spikes or extreme values
	-- Min: 1/240 fps (4.16ms) - high refresh rate monitors
	-- Max: 1/15 fps (66ms) - severe frame drops (prevents huge corrections)
	dt = math.clamp(dt, 1 / 240, 1 / 15)

	for userId, remoteData in pairs(self.RemotePlayers) do
		-- Validate character still exists
		if not remoteData.Character or not remoteData.Character.Parent or not remoteData.Character.PrimaryPart then
			self.RemotePlayers[userId] = nil
			continue
		end

		local primaryPart = remoteData.Character.PrimaryPart
		local buffer = remoteData.SnapshotBuffer

		-- Need at least 1 snapshot to do anything
		if #buffer < 1 then
			continue
		end

		-- Get the most recent snapshot (authority truth)
		local latestSnapshot = buffer[#buffer]

		-- Calculate render time (where we should be in the timeline)
		local renderTime = currentTime - remoteData.BufferDelay

		-- Find target state at render time
		local targetPosition, targetRotation, targetIsGrounded, targetAnimationId, targetRigTilt =
			self:GetStateAtTime(buffer, renderTime)

		if not targetPosition then
			-- Fallback to latest snapshot
			targetPosition = latestSnapshot.Position
			targetRotation = latestSnapshot.Rotation
			targetIsGrounded = latestSnapshot.IsGrounded
			targetAnimationId = latestSnapshot.AnimationId
			targetRigTilt = latestSnapshot.RigTilt or 0
		end

		-- Initialize simulated state if needed
		if not remoteData.SimulatedPosition then
			remoteData.SimulatedPosition = targetPosition
		end

		-- Detect teleports (large position changes that should snap, not interpolate)
		local positionError = targetPosition - remoteData.SimulatedPosition
		local positionErrorMagnitude = positionError.Magnitude
		local teleportThreshold = 150 -- If player moves >150 studs, it's a teleport - snap everything

		-- Check for teleport
		if positionErrorMagnitude > teleportThreshold then
			-- Teleport detected - snap position instantly
			remoteData.SimulatedPosition = targetPosition

			if ReplicationConfig.Debug.LogInterpolation then
				Log:Debug("REPLICATOR_REMOTE", "Teleport detected - snapping position", {
					Distance = string.format("%.1f", positionErrorMagnitude),
				})
			end
		else
			-- Pure interpolation - smooth toward target position with no velocity extrapolation
			-- This prevents visual clipping through floors/walls when players hit jump pads or land from falls
			local correctionStrength = 15 -- High strength - trust server position
			local positionCorrection = positionError * (1 - math.exp(-correctionStrength * dt))
			remoteData.SimulatedPosition = remoteData.SimulatedPosition + positionCorrection
		end

		-- Step 4: Smooth rotation
		local targetDirection = (targetRotation * Vector3.new(0, 0, -1)).Unit
		local currentDirection = remoteData.SmoothDirection or targetDirection
		local smoothedDirection = currentDirection:Lerp(targetDirection, 1 - math.exp(-15 * dt))
		remoteData.SmoothDirection = smoothedDirection

		-- Build final CFrame
		-- Use smoothedDirection only if it's significant enough to prevent jitter at low speeds
		local directionMagnitude = smoothedDirection.Magnitude
		local cf
		if directionMagnitude > 0.01 then
			-- Normal case: use direction to orient character
			cf = CFrame.new(remoteData.SimulatedPosition, remoteData.SimulatedPosition + smoothedDirection)
		else
			-- Nearly stationary: keep previous rotation to prevent jitter
			cf = CFrame.new(remoteData.SimulatedPosition)
				* (remoteData.LastCFrame and remoteData.LastCFrame.Rotation or targetRotation)
		end
		remoteData.LastCFrame = cf

		-- Apply to character
		primaryPart.CFrame = cf

		-- Apply rig rotation from replicated state (pass cached offset for performance)
		self:ApplyReplicatedRigRotation(remoteData.Character, primaryPart, targetRigTilt, remoteData.RigBaseOffset)

		-- Handle head replication (cached reference)
		if remoteData.Head and remoteData.Head.Anchored then
			remoteData.Head.CFrame = cf * remoteData.HeadOffset
		end

		-- Handle animation changes
		if remoteData.LastAnimationId ~= targetAnimationId then
			-- Animation changed, play new animation for this player
			local animationName = Config.Animation.AnimationNames[targetAnimationId]
			if animationName then
				-- Cache AnimationController on first use for performance
				if not self.AnimationController then
					self.AnimationController = ServiceRegistry:GetController("AnimationController")
				end

				if self.AnimationController then
					-- Handle JumpCancel variants (JumpCancel1, JumpCancel2, JumpCancel3)
					-- Extract variant index and convert to base name "JumpCancel"
					local variantIndex = nil
					if animationName:match("^JumpCancel%d$") then
						-- Extract the number from the end (JumpCancel1 -> 1)
						variantIndex = tonumber(animationName:match("%d$"))
						animationName = "JumpCancel" -- Use base name for lookup
					end

					-- Use existing PlayAnimationForOtherPlayer with animation name and variant
					self.AnimationController:PlayAnimationForOtherPlayer(
						remoteData.Player,
						animationName,
						nil, -- category (auto-detected)
						variantIndex
					)
				end
			end
			remoteData.LastAnimationId = targetAnimationId
		end

		-- Update last grounded state for next frame's landing/jump detection
		remoteData.LastIsGrounded = targetIsGrounded

		self.InterpolationsPerSecond = self.InterpolationsPerSecond + 1

		if ReplicationConfig.Debug.LogInterpolation then
			local timeSinceLastPacket = currentTime - remoteData.LastPacketTime

			-- Log every 60 frames (~1 second) to avoid spam
			if not remoteData._debugFrameCount then
				remoteData._debugFrameCount = 0
			end
			remoteData._debugFrameCount = remoteData._debugFrameCount + 1

			if remoteData._debugFrameCount >= 60 then
				remoteData._debugFrameCount = 0

				-- Calculate actual position from latest snapshot
				local actualPosition = latestSnapshot.Position
				local renderedPosition = remoteData.SimulatedPosition
				local actualError = (actualPosition - renderedPosition).Magnitude

				Log:Debug("REPLICATOR_REMOTE", "Position analysis", {
					Player = remoteData.Player.Name,
					BufferSize = #buffer,
					BufferDelay = string.format("%.0fms", remoteData.BufferDelay * 1000),
					TargetError = string.format("%.2f", positionErrorMagnitude), -- Error from buffered target
					ActualError = string.format("%.2f", actualError), -- Error from latest snapshot
					TimeSincePacket = string.format("%.0fms", timeSinceLastPacket * 1000),
				})
			end
		end
	end
end

-- Get interpolated state at a specific time from buffer
function RemoteReplicator:GetStateAtTime(buffer, renderTime)
	-- Find the two snapshots that bracket the render time
	local from, to = nil, nil

	for i = 1, #buffer - 1 do
		local current = buffer[i]
		local next = buffer[i + 1]

		if current.ReceiveTime <= renderTime and next.ReceiveTime >= renderTime then
			from = current
			to = next
			break
		end
	end

	-- If no bracket found, hold last position (pure interpolation only, no extrapolation)
	if not from or not to then
		local latest = buffer[#buffer]

		-- Hold last position - no prediction/extrapolation
		return latest.Position,
			latest.Rotation,
			latest.IsGrounded,
			latest.AnimationId,
			latest.RigTilt or 0
	end

	-- Normal interpolation between snapshots
	local timeDiff = to.ReceiveTime - from.ReceiveTime
	local alpha = 0
	if timeDiff > 0 then
		alpha = (renderTime - from.ReceiveTime) / timeDiff
		alpha = math.clamp(alpha, 0, 1)
	end

	local position = from.Position:Lerp(to.Position, alpha)
	local rotation = from.Rotation:Lerp(to.Rotation, alpha)
	-- Use 'to' state for boolean/enum values (don't interpolate)
	local isGrounded = to.IsGrounded
	local animationId = to.AnimationId
	-- Interpolate rig tilt smoothly
	local fromTilt = from.RigTilt or 0
	local toTilt = to.RigTilt or 0
	local rigTilt = fromTilt + (toTilt - fromTilt) * alpha

	return position, rotation, isGrounded, animationId, rigTilt
end

function RemoteReplicator:RegisterRemotePlayer(player)
	if player == Players.LocalPlayer then
		return -- Don't register local player
	end

	-- Will be populated when first state is received
	Log:Debug("REPLICATOR_REMOTE", "Awaiting first state for player", {
		Player = player.Name,
	})
end

function RemoteReplicator:UnregisterRemotePlayer(player)
	self.RemotePlayers[player.UserId] = nil

	Log:Debug("REPLICATOR_REMOTE", "Unregistered remote player", {
		Player = player.Name,
	})
end

function RemoteReplicator:GetRemotePlayerState(player)
	local remoteData = self.RemotePlayers[player.UserId]
	return remoteData and remoteData.TargetState
end

function RemoteReplicator:GetTrackedPlayerCount()
	local count = 0
	for _ in pairs(self.RemotePlayers) do
		count = count + 1
	end
	return count
end

function RemoteReplicator:GetPerformanceStats()
	-- Calculate global packet loss rate
	local totalExpected = self.TotalPacketsReceived + self.TotalPacketsLost
	local globalLossRate = 0
	if totalExpected > 0 then
		globalLossRate = self.TotalPacketsLost / totalExpected
	end
	self.GlobalPacketLossRate = globalLossRate

	-- Calculate per-player packet loss stats
	local playerLossStats = {}
	for _userId, remoteData in pairs(self.RemotePlayers) do
		if remoteData.Player then
			table.insert(playerLossStats, {
				Player = remoteData.Player.Name,
				LossRate = remoteData.PacketLossRate or 0,
				PacketsReceived = remoteData.PacketsReceived or 0,
				PacketsExpected = remoteData.PacketsExpected or 0,
				BufferDelay = remoteData.BufferDelay or 0,
			})
		end
	end

	return {
		Interpolations = self.InterpolationsPerSecond,
		StatesReceived = self.StatesReceivedPerSecond,
		TrackedPlayers = self:GetTrackedPlayerCount(),
		PacketsReceived = self.TotalPacketsReceived,
		PacketsLost = self.TotalPacketsLost,
		GlobalPacketLossRate = globalLossRate,
		PlayerLossStats = playerLossStats,
	}
end

-- Reset performance counters every second
RunService.Heartbeat:Connect(function()
	local currentTime = tick()
	if not RemoteReplicator._lastPerfReset or currentTime - RemoteReplicator._lastPerfReset >= 1.0 then
		RemoteReplicator.InterpolationsPerSecond = 0
		RemoteReplicator.StatesReceivedPerSecond = 0
		RemoteReplicator._lastPerfReset = currentTime
	end
end)

function RemoteReplicator:ApplyReplicatedRigRotation(character, primaryPart, rigTilt, rigBaseOffset)
	-- Apply the replicated rig tilt using BulkMoveTo (EXACTLY like local player)
	-- All rig parts get the SAME offset - Motor6Ds maintain internal structure

	-- Use CharacterLocations to find rig in workspace.Rigs
	local rig = CharacterLocations:GetRig(character)
	if not rig or not rigBaseOffset then
		return
	end

	-- Apply tilt rotation (rigTilt is already in degrees)
	local tiltRotation = CFrame.Angles(math.rad(rigTilt), 0, 0)
	local rigOffset = rigBaseOffset * tiltRotation

	-- ALL rig parts get the SAME CFrame (same as local player line 159)
	-- Motor6Ds maintain the rig's internal structure automatically
	local parts = {}
	local cframes = {}
	local targetCFrame = primaryPart.CFrame * rigOffset

	for _, part in pairs(rig:GetDescendants()) do
		if part:IsA("BasePart") then
			table.insert(parts, part)
			table.insert(cframes, targetCFrame) -- Same CFrame for all parts!
		end
	end

	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return RemoteReplicator
