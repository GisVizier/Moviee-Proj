# NETWORK REPLICATION DOCUMENTATION

> **Purpose:** Complete documentation of character state synchronization, compression, and network architecture.

---

## TABLE OF CONTENTS

1. [System Overview](#system-overview)
2. [RemoteEvent Management](#remoteevent-management)
3. [Character State Replication](#character-state-replication)
4. [Compression System](#compression-system)
5. [Interpolation & Smoothing](#interpolation--smoothing)
6. [Anti-Cheat Architecture](#anti-cheat-architecture)
7. [Performance Optimization](#performance-optimization)

---

## SYSTEM OVERVIEW

### Network Architecture

This project uses a **client-authoritative** movement model with **server relay** for other players:

```
┌─────────────────┐
│  LOCAL CLIENT   │
│                 │
│  1. Simulate    │
│     physics     │──┐
│  2. Send state  │  │ 60Hz (CharacterStateUpdate)
│     to server   │  │ UnreliableRemoteEvent
└─────────────────┘  │
                      │
                      ↓
            ┌─────────────────┐
            │     SERVER      │
            │                 │
            │  1. Receive     │
            │     states      │
            │  2. (Validate)  │──┐
            │  3. Broadcast   │  │ 60Hz (CharacterStateReplicated)
            │                 │  │ UnreliableRemoteEvent
            └─────────────────┘  │
                      │          │
                      ↓          │
            ┌─────────────────┐  │
            │ OTHER CLIENTS   │←─┘
            │                 │
            │  1. Receive     │
            │     states      │
            │  2. Interpolate │
            │  3. Render      │
            └─────────────────┘
```

### Update Rates

| Source | Destination | Rate | Event Type | Bandwidth per Player |
|--------|-------------|------|------------|---------------------|
| Client | Server | 60 Hz | UnreliableRemoteEvent | ~2.4 KB/s (40 bytes × 60) |
| Server | All Clients | 60 Hz | UnreliableRemoteEvent | ~2.4 KB/s × N players |

**Configuration:**
```lua
-- File: ReplicatedStorage/Configs/ReplicationConfig.lua

ReplicationConfig.UpdateRates = {
    ClientToServer = 60,  -- 60 Hz (16.6ms interval)
    ServerToClients = 60, -- 60 Hz (16.6ms interval)
}
```

---

## REMOTEEVENT MANAGEMENT

### Centralized Event Registry
**File:** `ReplicatedStorage/Modules/RemoteEvents.lua`

All network events defined in single table for easy management:

```lua
local EVENT_DEFINITIONS = {
    -- ============================================
    -- HIGH-FREQUENCY EVENTS (UnreliableRemoteEvent)
    -- ============================================
    {
        name = "CharacterStateUpdate",
        description = "Client sends character state to server (60Hz)",
        unreliable = true,  -- ⚠️ CRITICAL: Allows true 60Hz without throttling
    },
    {
        name = "CharacterStateReplicated",
        description = "Server broadcasts character states to all clients (60Hz)",
        unreliable = true,
    },

    -- ============================================
    -- LOW-FREQUENCY EVENTS (RemoteEvent - reliable)
    -- ============================================
    { name = "CharacterSpawned", description = "Character successfully spawned" },
    { name = "CharacterRemoving", description = "Character being removed" },
    { name = "RequestCharacterSpawn", description = "Client requests spawn" },
    { name = "PlayerDied", description = "Client reports death (fall/damage)" },
    { name = "PlayerKilled", description = "Server broadcasts death to all clients" },
    { name = "ServerCorrection", description = "Server corrects client position (anti-cheat)" },
    { name = "PlayAnimation", description = "Animation playback request" },
    { name = "PlaySound", description = "Sound playback request" },
    -- ... more events
}
```

### UnreliableRemoteEvent vs RemoteEvent

| Aspect | RemoteEvent (Reliable) | UnreliableRemoteEvent (Unreliable) |
|--------|------------------------|-----------------------------------|
| **Delivery** | Guaranteed | Best-effort (UDP-like) |
| **Ordering** | In-order | May arrive out-of-order |
| **Throttling** | Roblox throttles at ~60Hz | True high-frequency (no throttling) |
| **Packet Loss** | ~24% artificial (Roblox retransmit) | ~5-10% natural network loss |
| **Use Case** | Critical events (death, damage, spawns) | High-frequency position updates |

**When to Use Unreliable:**
- ✅ Character position updates (60Hz)
- ✅ Animation state changes (high frequency)
- ✅ Visual effects (non-critical)

**When to Use Reliable:**
- ✅ Death/respawn notifications
- ✅ Damage application
- ✅ Server corrections (anti-cheat)
- ✅ Important state changes (round start/end)

### RemoteEvent API

```lua
local RemoteEvents = require(Locations.Modules.RemoteEvents)

-- Server-side
RemoteEvents:FireClient("EventName", player, arg1, arg2, ...)
RemoteEvents:FireAllClients("EventName", arg1, arg2, ...)
RemoteEvents:ConnectServer("EventName", function(player, arg1, arg2, ...)
    -- Handle event
end)

-- Client-side
RemoteEvents:FireServer("EventName", arg1, arg2, ...)
RemoteEvents:ConnectClient("EventName", function(arg1, arg2, ...)
    -- Handle event
end)
```

**Auto-Creation:**
Events are auto-created in `ReplicatedStorage/RemoteEvents` folder on server start.

---

## CHARACTER STATE REPLICATION

### Client → Server Flow
**File:** `StarterPlayerScripts/Systems/Replication/ClientReplicator.lua`

#### Function: `ClientReplicator:SendStateUpdate()`

**Called:** Every frame (60 FPS) by RunService.Heartbeat

**Data Sent:**
```lua
{
    Position = Vector3,         -- Character position (12 bytes)
    Rotation = float (Y-only),  -- Camera/character facing (4 bytes)
    Velocity = Vector3,         -- Movement velocity (12 bytes)
    Timestamp = float64,        -- Client timestamp (8 bytes)
    IsGrounded = boolean,       -- Ground state (1 byte)
    AnimationId = uint8,        -- Current animation enum (1 byte)
    RigTilt = uint8,            -- Rig rotation angle (1 byte)
    SequenceNumber = uint16,    -- Packet sequence (2 bytes)
}
-- TOTAL: 40 bytes (uncompressed)
```

**Code Pattern:**
```lua
function ClientReplicator:SendStateUpdate()
    local primaryPart = self.Character.PrimaryPart
    if not primaryPart then return end

    -- Get current state
    local position = primaryPart.Position
    local rotation = primaryPart.CFrame
    local velocity = primaryPart.AssemblyLinearVelocity
    local isGrounded = MovementStateManager.IsGrounded
    local animationId = AnimationController.CurrentAnimationId or 1

    -- Check if position changed enough (delta compression)
    if not CompressionUtils:ShouldSendPositionUpdate(self.LastSentPosition, position) then
        return  -- Skip update (player hasn't moved enough)
    end

    -- Compress state to buffer
    local compressedState = CompressionUtils:SerializeToBuffer(
        position,
        rotation,
        velocity,
        tick(),
        isGrounded,
        animationId,
        self.CurrentRigTilt or 0,
        self.SequenceNumber
    )

    -- Send via UnreliableRemoteEvent (60Hz)
    RemoteEvents:FireServer("CharacterStateUpdate", compressedState)

    -- Update tracking
    self.LastSentPosition = position
    self.SequenceNumber = (self.SequenceNumber + 1) % 65536  -- Wraps at 65535
end
```

**Delta Compression:**
```lua
-- Only send updates if position changed > 0.1 studs
function CompressionUtils:ShouldSendPositionUpdate(oldPosition, newPosition)
    if not oldPosition then
        return true  -- Always send first update
    end

    local delta = (newPosition - oldPosition).Magnitude
    return delta >= ReplicationConfig.Compression.MinPositionDelta  -- 0.1 studs
end
```

**Bandwidth Savings:**
- Idle players: ~0 bytes/s (no updates sent)
- Moving players: ~2.4 KB/s (40 bytes × 60 Hz)
- Delta compression: ~40-60% reduction in stationary scenarios

---

### Server Processing
**File:** `ServerScriptService/Services/ServerReplicator.lua`

#### Function: `ServerReplicator:OnCharacterStateUpdate(player, compressedState)`

**Purpose:** Receives client state, validates (optional), and caches for broadcast

**Code Pattern:**
```lua
function ServerReplicator:OnCharacterStateUpdate(player, compressedState)
    -- Decompress state
    local state = CompressionUtils:DecompressState(compressedState)
    if not state then
        LogService:Warn("REPLICATION", "Failed to decompress state", {
            Player = player.Name,
        })
        return
    end

    -- ⚠️ Anti-cheat validation (currently commented out)
    -- if not self:ValidateStateUpdate(player, state) then
    --     return  -- Reject invalid update
    -- end

    -- Cache state for broadcast
    local playerData = self.PlayerStates[player]
    if not playerData then
        playerData = {
            LastState = state,
            LastUpdateTime = tick(),
            FrameHistory = {},  -- For lag compensation
            CachedCompressedState = compressedState,  -- Re-use compressed buffer
        }
        self.PlayerStates[player] = playerData
    else
        playerData.LastState = state
        playerData.LastUpdateTime = tick()
        playerData.CachedCompressedState = compressedState
    end

    -- Add to frame history (lag compensation)
    if ReplicationConfig.ServerHistory.EnableFrameHistory then
        self:AddToFrameHistory(player, state)
    end
end
```

**Frame History (Lag Compensation):**
```lua
function ServerReplicator:AddToFrameHistory(player, state)
    local playerData = self.PlayerStates[player]
    if not playerData then return end

    -- Add to history queue
    table.insert(playerData.FrameHistory, {
        State = state,
        Timestamp = state.Timestamp,
    })

    -- Limit history size (1 second at 60Hz = 60 frames)
    local maxFrames = ReplicationConfig.ServerHistory.MaxFrames  -- 60
    if #playerData.FrameHistory > maxFrames then
        table.remove(playerData.FrameHistory, 1)  -- Remove oldest
    end
end

-- Usage: Rewind player position for hit validation
function ServerReplicator:GetPlayerStateAtTime(player, timestamp)
    local playerData = self.PlayerStates[player]
    if not playerData then return nil end

    -- Find closest frame to timestamp
    for i = #playerData.FrameHistory, 1, -1 do
        local frame = playerData.FrameHistory[i]
        if frame.Timestamp <= timestamp then
            return frame.State
        end
    end

    return nil  -- No frame found
end
```

---

### Server → Clients Broadcast
**File:** `ServerScriptService/Services/ServerReplicator.lua`

#### Function: `ServerReplicator:BroadcastStates()`

**Called:** Every frame (60 FPS) by RunService.Heartbeat

**Optimization:** Batches multiple player states into single packet

**Code Pattern:**
```lua
function ServerReplicator:BroadcastStates()
    local batch = {}

    -- Collect all player states
    for player, playerData in pairs(self.PlayerStates) do
        if playerData.LastState and playerData.CachedCompressedState and player.Parent then
            table.insert(batch, {
                UserId = player.UserId,
                State = playerData.CachedCompressedState,  -- Re-use compressed buffer
            })
        end
    end

    -- Broadcast all at once
    if #batch > 0 then
        RemoteEvents:FireAllClients("CharacterStateReplicated", batch)
    end
end
```

**Batch Structure:**
```lua
batch = {
    { UserId = 12345, State = buffer },  -- Player 1
    { UserId = 67890, State = buffer },  -- Player 2
    -- ... more players
}
```

**Bandwidth:**
- 10 players × 40 bytes × 60 Hz = **24 KB/s** per client
- 20 players × 40 bytes × 60 Hz = **48 KB/s** per client

---

### Client Reception & Interpolation
**File:** `StarterPlayerScripts/Systems/Replication/RemoteReplicator.lua`

#### Function: `RemoteReplicator:OnCharacterStateReplicated(batch)`

**Purpose:** Receives other players' states and applies with interpolation

**Code Pattern:**
```lua
function RemoteReplicator:OnCharacterStateReplicated(batch)
    for _, entry in ipairs(batch) do
        local targetPlayer = Players:GetPlayerByUserId(entry.UserId)

        -- Skip local player (we simulate ourselves)
        if targetPlayer == LocalPlayer then
            continue
        end

        if targetPlayer and targetPlayer.Character then
            -- Decompress state
            local state = CompressionUtils:DecompressState(entry.State)
            if not state then
                continue
            end

            -- Apply to character with interpolation
            self:ApplyStateToCharacter(targetPlayer.Character, state)
        end
    end
end

function RemoteReplicator:ApplyStateToCharacter(character, state)
    local primaryPart = character.PrimaryPart
    if not primaryPart then return end

    -- Get interpolation settings
    local interpolationDelay = ReplicationConfig.Interpolation.InterpolationDelay  -- 0.1s
    local smoothingTime = ReplicationConfig.Interpolation.SmoothingTime  -- 0.08s

    -- Calculate target position (with interpolation delay)
    local targetPosition = state.Position
    local targetRotation = CFrame.Angles(0, state.Rotation, 0)

    -- Check if teleport needed (too far away)
    local currentPosition = primaryPart.Position
    local distance = (targetPosition - currentPosition).Magnitude

    if distance > ReplicationConfig.Interpolation.MaxSnapDistance then
        -- Teleport (too far for smooth interpolation)
        primaryPart.CFrame = CFrame.new(targetPosition) * targetRotation
    else
        -- Smooth interpolation
        local alpha = math.min(1, deltaTime / smoothingTime)
        local newPosition = currentPosition:Lerp(targetPosition, alpha)
        primaryPart.CFrame = CFrame.new(newPosition) * targetRotation
    end

    -- Apply velocity (for visual prediction)
    if ReplicationConfig.Interpolation.UseVelocityPrediction then
        primaryPart.AssemblyLinearVelocity = state.Velocity
    end

    -- Apply animation
    self:ApplyAnimation(character, state.AnimationId)
end
```

---

## COMPRESSION SYSTEM

### Serialization Format
**File:** `ReplicatedStorage/Utils/CompressionUtils.lua`

**Buffer Layout (40 bytes):**
```
Offset  | Type      | Field            | Bytes | Precision
--------|-----------|------------------|-------|---------------------------
0-11    | Vector3   | Position         | 12    | Full (float32 × 3)
12-15   | Float32   | Rotation (Y)     | 4     | Full radians
16-27   | Vector3   | Velocity         | 12    | Full (float32 × 3)
28-35   | Float64   | Timestamp        | 8     | Full precision
36      | Boolean   | IsGrounded       | 1     | true/false
37      | Uint8     | AnimationId      | 1     | 0-255
38      | Uint8     | RigTilt          | 1     | 0-255 (angle)
39-40   | Uint16    | SequenceNumber   | 2     | 0-65535
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
TOTAL: 40 bytes
```

### Sera Integration
**File:** `ReplicatedStorage/Utils/Sera/`

**Purpose:** Type-safe buffer serialization library

**Schema Definition:**
```lua
-- File: ReplicatedStorage/Utils/Sera/Schemas.lua

local Sera = require(Locations.Modules.Utils.Sera)

SeraSchemas.CharacterState = Sera.Schema({
    Position = Sera.Vector3,       -- 12 bytes (float32 × 3)
    Rotation = Sera.Float32,       -- 4 bytes (radians)
    Velocity = Sera.Vector3,       -- 12 bytes (float32 × 3)
    Timestamp = Sera.Float64,      -- 8 bytes (full precision)
    IsGrounded = Sera.Boolean,     -- 1 byte
    AnimationId = Sera.Uint8,      -- 1 byte (0-255)
    RigTilt = Sera.Uint8,          -- 1 byte (angle 0-255)
    SequenceNumber = Sera.Uint16,  -- 2 bytes (0-65535)
})
```

**Serialization:**
```lua
function CompressionUtils:SerializeToBuffer(position, rotation, velocity, timestamp, isGrounded, animationId, rigTilt, sequenceNumber)
    local _, rotationY, _ = rotation:ToEulerAnglesYXZ()

    -- Serialize with Sera (type-safe)
    local buf, err = Sera.Serialize(SeraSchemas.CharacterState, {
        Position = position,
        Rotation = rotationY,  -- Y-only (radians)
        Velocity = velocity,
        Timestamp = timestamp,
        IsGrounded = isGrounded,
        AnimationId = animationId or 1,
        RigTilt = rigTilt or 0,
        SequenceNumber = sequenceNumber or 0,
    })

    if not buf then
        LogService:Warn("COMPRESSION", "Serialization failed", { Error = err })
        return nil
    end

    return buf
end
```

**Deserialization:**
```lua
function CompressionUtils:DecompressState(buffer)
    local data, err = Sera.Deserialize(SeraSchemas.CharacterState, buffer)

    if not data then
        LogService:Warn("COMPRESSION", "Deserialization failed", { Error = err })
        return nil
    end

    return {
        Position = data.Position,
        Rotation = data.Rotation,  -- Y-angle (radians)
        Velocity = data.Velocity,
        Timestamp = data.Timestamp,
        IsGrounded = data.IsGrounded,
        AnimationId = data.AnimationId,
        RigTilt = data.RigTilt,
        SequenceNumber = data.SequenceNumber,
    }
end
```

### Compression Optimizations

**1. Y-Only Rotation (83% reduction):**
```lua
-- Full CFrame rotation: 12 bytes (3 angles × 4 bytes)
-- Y-only rotation: 4 bytes (1 angle × 4 bytes)
-- Savings: 67% reduction (12 → 4 bytes)

local _, rotationY, _ = cframe:ToEulerAnglesYXZ()
-- Only send rotationY (characters don't pitch/roll)
```

**2. Animation Enum (95% reduction):**
```lua
-- String animation name: ~20 bytes ("WalkingForward")
-- Uint8 enum: 1 byte (14 for WalkingForward)
-- Savings: 95% reduction (20 → 1 byte)

AnimationConfig.AnimationEnum = {
    IdleStanding = 1,
    IdleCrouching = 2,
    WalkingForward = 14,
    -- ... more
}
```

**3. Delta Compression (40-60% reduction):**
```lua
-- Only send updates if position changed > 0.1 studs
-- Idle players send 0 bytes/s instead of 2.4 KB/s
-- Moving players send only changed values

if (newPosition - oldPosition).Magnitude < 0.1 then
    return  -- Don't send update
end
```

---

## INTERPOLATION & SMOOTHING

### Configuration
**File:** `ReplicatedStorage/Configs/ReplicationConfig.lua`

```lua
ReplicationConfig.Interpolation = {
    InterpolationUpdateRate = 60,           -- How often to update (Hz)
    InterpolationDelay = 0.1,               -- Buffer delay (seconds)
    InterpolationMode = "Velocity",         -- "Linear", "Velocity", or "None"
    EnableSmoothing = true,                 -- Smooth transitions
    SmoothingTime = 0.08,                   -- Time to reach target (seconds)
    MaxSnapDistance = 15,                   -- Teleport if > 15 studs away
    UseVelocityPrediction = true,           -- Use velocity for prediction
}
```

### Interpolation Modes

**1. Linear Interpolation:**
```lua
-- Smooth lerp from current to target position
local alpha = deltaTime / smoothingTime
local newPosition = currentPosition:Lerp(targetPosition, alpha)
```

**2. Velocity Prediction:**
```lua
-- Use velocity to predict next position
local predictedPosition = targetPosition + (targetVelocity * interpolationDelay)
local newPosition = currentPosition:Lerp(predictedPosition, alpha)
```

**3. Snap (No Interpolation):**
```lua
-- Instant teleport (used when distance > MaxSnapDistance)
primaryPart.CFrame = CFrame.new(targetPosition)
```

### When to Snap vs Interpolate

```lua
local distance = (targetPosition - currentPosition).Magnitude

if distance > MaxSnapDistance then
    -- SNAP (instant teleport)
    -- Used when: player teleported, respawned, or too far away
    primaryPart.CFrame = CFrame.new(targetPosition)
else
    -- INTERPOLATE (smooth movement)
    -- Used for normal movement
    local alpha = deltaTime / smoothingTime
    local newPosition = currentPosition:Lerp(targetPosition, alpha)
    primaryPart.CFrame = CFrame.new(newPosition)
end
```

---

## ANTI-CHEAT ARCHITECTURE

### Current State
**Status:** Infrastructure exists but validation is **commented out** in `ServerReplicator.lua`

### Planned Validations

**1. Speed Validation:**
```lua
function ServerReplicator:ValidateSpeed(player, oldPosition, newPosition, deltaTime)
    local distance = (newPosition - oldPosition).Magnitude
    local speed = distance / deltaTime

    local maxSpeed = ReplicationConfig.AntiCheat.MaxSpeed  -- 150 studs/s
    local tolerance = ReplicationConfig.AntiCheat.SpeedTolerance  -- 1.25 (25% leniency)

    if speed > (maxSpeed * tolerance) then
        LogService:Warn("ANTICHEAT", "Speed violation", {
            Player = player.Name,
            Speed = speed,
            MaxSpeed = maxSpeed,
            Tolerance = tolerance,
        })

        -- Server correction
        RemoteEvents:FireClient("ServerCorrection", player, {
            Position = oldPosition,
            Timestamp = tick(),
            Reason = "SpeedExploit",
        })

        return false  -- Reject update
    end

    return true  -- Valid
end
```

**2. Teleport Detection:**
```lua
function ServerReplicator:ValidateTeleport(player, oldPosition, newPosition, deltaTime)
    local distance = (newPosition - oldPosition).Magnitude
    local threshold = ReplicationConfig.AntiCheat.TeleportDistanceThreshold  -- 100 studs

    if distance > threshold and deltaTime < 0.1 then
        LogService:Warn("ANTICHEAT", "Teleport violation", {
            Player = player.Name,
            Distance = distance,
            Threshold = threshold,
        })

        -- Kick player or correct position
        return false
    end

    return true
end
```

**3. Timestamp Validation:**
```lua
function ServerReplicator:ValidateTimestamp(player, clientTimestamp)
    local serverTime = tick()
    local timeDrift = math.abs(clientTimestamp - serverTime)

    local maxDrift = ReplicationConfig.AntiCheat.MaxTimestampDrift  -- 2 seconds

    if timeDrift > maxDrift then
        LogService:Warn("ANTICHEAT", "Timestamp violation", {
            Player = player.Name,
            ClientTimestamp = clientTimestamp,
            ServerTime = serverTime,
            Drift = timeDrift,
        })

        return false  -- Reject
    end

    return true
end
```

**4. Vertical Speed Validation:**
```lua
function ServerReplicator:ValidateVerticalSpeed(player, oldPosition, newPosition, deltaTime)
    local verticalDistance = math.abs(newPosition.Y - oldPosition.Y)
    local verticalSpeed = verticalDistance / deltaTime

    local maxVerticalSpeed = ReplicationConfig.AntiCheat.MaxVerticalSpeed  -- 100 studs/s

    if verticalSpeed > maxVerticalSpeed then
        LogService:Warn("ANTICHEAT", "Vertical speed violation", {
            Player = player.Name,
            VerticalSpeed = verticalSpeed,
            MaxVerticalSpeed = maxVerticalSpeed,
        })

        return false
    end

    return true
end
```

### Server Correction Flow

```
1. Client sends invalid position
       ↓
2. Server detects violation (speed/teleport/timestamp)
       ↓
3. Server logs warning
       ↓
4. Server sends ServerCorrection event to client
       ↓
5. Client receives correction
       ↓
6. Client snaps to corrected position
       ↓
7. Client resumes normal updates
```

**Client-Side Correction Handler:**
```lua
-- File: StarterPlayerScripts/Systems/Replication/ClientReplicator.lua

RemoteEvents:ConnectClient("ServerCorrection", function(data)
    LogService:Warn("REPLICATION", "Server correction received", {
        Reason = data.Reason,
        Position = data.Position,
    })

    local primaryPart = LocalPlayer.Character.PrimaryPart
    if primaryPart then
        -- Snap to corrected position
        primaryPart.CFrame = CFrame.new(data.Position)

        -- Reset velocity
        primaryPart.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end
end)
```

### Integration Steps

1. **Uncomment validation in ServerReplicator:**
   ```lua
   function ServerReplicator:OnCharacterStateUpdate(player, compressedState)
       local state = CompressionUtils:DecompressState(compressedState)

       -- UNCOMMENT THIS:
       if not self:ValidateStateUpdate(player, state) then
           return  -- Reject invalid update
       end

       -- ... rest of function
   end
   ```

2. **Configure thresholds in ReplicationConfig:**
   ```lua
   ReplicationConfig.AntiCheat = {
       MaxSpeed = 150,              -- Adjust based on gameplay
       MaxVerticalSpeed = 100,
       SpeedTolerance = 1.25,       -- 25% leniency for latency
       TeleportDistanceThreshold = 100,
       MaxTimestampDrift = 2,
   }
   ```

3. **Implement banning system:**
   ```lua
   -- Track violations per player
   self.ViolationCounts[player] = (self.ViolationCounts[player] or 0) + 1

   if self.ViolationCounts[player] > MAX_VIOLATIONS then
       player:Kick("Anti-cheat violation")
   end
   ```

---

## PERFORMANCE OPTIMIZATION

### Bandwidth Optimization

**1. Delta Compression:**
```lua
-- Only send updates when position changes > 0.1 studs
-- Savings: ~40-60% for stationary players

if (newPosition - oldPosition).Magnitude < 0.1 then
    return  -- Skip update
end
```

**2. Buffer Re-use:**
```lua
-- Server caches compressed buffer (avoid re-serialization)
playerData.CachedCompressedState = compressedState

-- Broadcast cached buffer (no re-compression needed)
RemoteEvents:FireAllClients("CharacterStateReplicated", batch)
```

**3. Batch Broadcasting:**
```lua
-- Send all player states in single packet
-- Reduces overhead from multiple RemoteEvent calls

local batch = {}
for player, playerData in pairs(self.PlayerStates) do
    table.insert(batch, {
        UserId = player.UserId,
        State = playerData.CachedCompressedState,
    })
end

RemoteEvents:FireAllClients("CharacterStateReplicated", batch)  -- Single call
```

### CPU Optimization

**1. Raycast Caching:**
```lua
-- Cache raycast results for 100ms
local cached = raycastCache[cacheKey]
if cached and (currentTime - cached.timestamp) < 0.1 then
    return cached.result  -- Use cached
end
```

**2. Update Rate Limiting:**
```lua
-- Only update at configured rate (60Hz default)
local timeSinceLastUpdate = tick() - self.LastUpdateTime
if timeSinceLastUpdate < (1 / UpdateRate) then
    return  -- Too soon
end
```

**3. Interpolation Smoothing:**
```lua
-- Use lerp instead of instant position updates
-- Reduces visual jitter and CPU spikes

local alpha = math.min(1, deltaTime / smoothingTime)
local newPosition = currentPosition:Lerp(targetPosition, alpha)
```

### Memory Optimization

**1. Frame History Limiting:**
```lua
-- Only store last 60 frames (1 second at 60Hz)
if #playerData.FrameHistory > MaxFrames then
    table.remove(playerData.FrameHistory, 1)  -- Remove oldest
end
```

**2. Player State Cleanup:**
```lua
-- Remove disconnected players from cache
Players.PlayerRemoving:Connect(function(player)
    self.PlayerStates[player] = nil
    self.ViolationCounts[player] = nil
end)
```

### Bandwidth Summary

| Scenario | Bandwidth per Player | Notes |
|----------|---------------------|-------|
| **Idle** | 0 bytes/s | Delta compression (no updates) |
| **Moving** | ~2.4 KB/s | 40 bytes × 60 Hz |
| **10 Players** | ~24 KB/s | Receiving 10 player states |
| **20 Players** | ~48 KB/s | Receiving 20 player states |

**Optimizations Applied:**
- Position: No compression (full precision) = 12 bytes
- Rotation: Y-only (4 bytes instead of 12) = **67% reduction**
- Animation: Enum (1 byte instead of 20) = **95% reduction**
- Delta: Skip updates when stationary = **40-60% reduction**

**Total Savings:** ~45-55% compared to unoptimized approach

