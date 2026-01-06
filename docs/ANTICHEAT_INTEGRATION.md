# ANTI-CHEAT INTEGRATION GUIDE

> **⚠️ IMPORTANT:** This document describes a **FUTURE IMPLEMENTATION PLAN ONLY**. NO anti-cheat is currently implemented in this project. All validation code has been disabled or removed. This guide serves as a reference for when anti-cheat implementation becomes necessary.

---

## TABLE OF CONTENTS

1. [Overview](#overview)
2. [Current State](#current-state)
3. [Future Implementation Considerations](#future-implementation-considerations)
4. [Position Validation System](#position-validation-system)
5. [Lag Compensation](#lag-compensation)
6. [Server Correction](#server-correction)
7. [Violation Tracking & Banning](#violation-tracking--banning)
8. [Implementation Roadmap](#implementation-roadmap)
9. [Testing & Tuning](#testing--tuning)

---

## OVERVIEW

### Why Anti-Cheat May Be Needed

This project uses **client-authoritative movement** where clients simulate physics locally and send positions to the server. This architecture provides:
- ✅ Instant responsiveness (no network round-trip)
- ✅ Smooth 60 FPS movement
- ✅ Server performance (no physics simulation)

But introduces potential security risks:
- ❌ Client can send fake positions (teleport exploits)
- ❌ Client can send impossible speeds (speed hacks)
- ❌ Client can manipulate timestamps (lag switch)

### Potential Anti-Cheat Strategy

**Server validates client positions** using:
1. **Position validation** - Detect teleportation and impossible position changes
2. **Timestamp validation** - Clock drift limits
3. **Server correction** - Snap client to valid position on violation

**⚠️ SPEED VALIDATION CHALLENGES:**

Simple speed checks **will NOT work** with this game due to:
- **Sliding System**: Speed gradually increases from 45 to 65+ studs/s with momentum
- **Airborne Bonuses**: Landing grants velocity bonuses based on fall distance (up to +20 studs/s)
- **Wall Jumps**: Provide instantaneous velocity boosts
- **Smooth Acceleration**: Speed changes are gradual, not fixed values
- **State Transitions**: Multiple movement states with different speed caps

**Any future speed validation must account for complex physics simulation on the client.**

---

## CURRENT STATE

### What Exists

**Configuration File:**
```lua
-- File: ReplicatedStorage/Configs/ReplicationConfig.lua

ReplicationConfig.AntiCheat = {
    MaxSpeed = 150,
    MaxVerticalSpeed = 100,
    SpeedTolerance = 1.25,
    TeleportDistanceThreshold = 100,
    TeleportTimeWindow = 0.1,
    EnableSpeedValidation = true,
    EnableTeleportDetection = true,
    EnableTimestampValidation = true,
    MaxTimestampDrift = 2,
    MaxViolationsBeforeKick = 10,
}
```

**Note:** This configuration exists but is **NOT USED** by any active code. It's only here for future reference.

---

### What Was Removed

**File:** `ServerScriptService/Services/ServerReplicator.lua`

All validation functions have been **removed or disabled**:
```lua
function ServerReplicator:OnCharacterStateUpdate(player, compressedState)
    local state = CompressionUtils:DecompressState(compressedState)

    -- Validation functions removed - anti-cheat will be added later
    -- No position, speed, or teleport validation is performed

    -- Rest of function (caching, broadcasting)
    -- ...
end
```

**Frame History** system exists but is only used for position caching, not lag compensation:
```lua
-- Currently active for network replication only
function ServerReplicator:AddToFrameHistory(player, state)
    table.insert(playerData.FrameHistory, {
        State = state,
        Timestamp = state.Timestamp,
    })

    -- Limit to 60 frames (1 second at 60Hz)
    if #playerData.FrameHistory > 60 then
        table.remove(playerData.FrameHistory, 1)
    end
end
```

---

### Why Anti-Cheat Was Disabled

1. **AI-Generated Code**: Previous anti-cheat implementation was automatically generated and not properly tested
2. **Speed Check Incompatibility**: Simple speed validation doesn't work with gradual acceleration system
3. **False Positives**: Risk of kicking legitimate players during slides, wall jumps, airborne bonuses
4. **Not a Priority**: Anti-cheat implementation is postponed until core gameplay is finalized

---

## FUTURE IMPLEMENTATION CONSIDERATIONS

### What MIGHT Work

**1. Position Teleport Detection**
- Detect instant position changes (> 100 studs in 0.1 seconds)
- Allow exceptions for respawns, round starts, admin commands
- **Pros**: Catches blatant teleport hacks
- **Cons**: Must handle legitimate gameplay teleports

**2. Timestamp Validation**
- Reject updates with future timestamps (client clock manipulation)
- Allow 2-second clock drift for network delay
- **Pros**: Simple and effective
- **Cons**: Minimal impact on actual exploits

**3. Vertical Speed Limits**
- Track vertical velocity changes over time
- Allow jumps (40 studs/s), wall jumps (48 studs/s), gravity acceleration
- **Pros**: Detects flying hacks
- **Cons**: Must account for wall jump chains, falling terminal velocity

---

### What WON'T Work

**❌ Simple Speed Checks**
```lua
-- This WILL NOT work:
if speed > MaxSpeed then
    kick(player)
end
```

**Why this fails:**
- Sliding speed: 45 → 50 → 55 → 60 → 65+ studs/s (gradual)
- Airborne bonus: Instant +10 to +20 studs/s on landing
- Wall jump boost: Instant velocity change
- Slope multipliers: Speed varies based on terrain angle
- Momentum preservation: Speed carries between states

**Better approach:** Track **acceleration rate** over time, not instantaneous speed:
```lua
-- Conceptual example (not implemented):
local maxAcceleration = 20  -- studs/s per second
local acceleration = (newSpeed - oldSpeed) / deltaTime

if acceleration > maxAcceleration and not isAirborne and not justLanded then
    -- Possible exploit
end
```

But even this has edge cases with slide buffering, jump cancels, etc.

---

## POSITION VALIDATION SYSTEM

### Teleport Detection (Future)

**Purpose:** Prevent instant position changes (teleport hacks)

**Conceptual Implementation:**
```lua
function ServerReplicator:ValidateTeleport(player, oldState, newState, deltaTime)
    local oldPosition = oldState.Position
    local newPosition = newState.Position

    -- Calculate total distance
    local distance = (newPosition - oldPosition).Magnitude

    -- Check if distance exceeds threshold in small time window
    local threshold = 100  -- studs
    local timeWindow = 0.1  -- seconds

    if distance > threshold and deltaTime < timeWindow then
        -- Possible teleport exploit
        LogService:Warn("ANTICHEAT", "Teleport violation", {
            Player = player.Name,
            Distance = distance,
            DeltaTime = deltaTime,
        })
        return false
    end

    return true
end
```

**Edge Cases to Handle:**
- **Respawns**: Character just spawned (allow first update)
- **Round Starts**: Teleported to spawn point (flag as legitimate)
- **Admin Commands**: Teleport commands for testing (whitelist admins)

---

### Timestamp Validation (Future)

**Purpose:** Prevent timestamp manipulation (lag switch, time travel)

**Conceptual Implementation:**
```lua
function ServerReplicator:ValidateTimestamp(player, clientTimestamp)
    local serverTime = tick()
    local timeDrift = math.abs(clientTimestamp - serverTime)
    local maxDrift = 2  -- seconds (accounts for clock skew + network delay)

    -- Reject future timestamps (suspicious)
    if clientTimestamp > serverTime + 0.5 then
        return false
    end

    -- Reject very old timestamps (lag switch)
    if serverTime - clientTimestamp > maxDrift then
        return false
    end

    return true
end
```

---

## LAG COMPENSATION

### Why Lag Compensation?

**Problem:** Client fires weapon at enemy, but enemy has moved by the time server receives hit

**Solution:** Server rewinds enemy position to where they were when client fired

### Frame History System

**Already Implemented:**
```lua
-- Server stores last 60 frames (1 second) of each player's position
self.PlayerStates[player].FrameHistory = {
    { State = {...}, Timestamp = 123.456 },
    { State = {...}, Timestamp = 123.473 },
    { State = {...}, Timestamp = 123.489 },
    -- ... up to 60 frames
}
```

**Note:** This system is **already active** for position caching. It can be used for lag compensation when weapon hit validation is implemented.

---

### Rewinding Player Position (Future)

**Conceptual Implementation:**
```lua
function ServerReplicator:GetPlayerStateAtTime(player, timestamp)
    local playerData = self.PlayerStates[player]
    if not playerData or not playerData.FrameHistory then
        return nil
    end

    -- Find closest frame to timestamp
    local closestFrame = nil
    local minDelta = math.huge

    for i = #playerData.FrameHistory, 1, -1 do
        local frame = playerData.FrameHistory[i]
        local delta = math.abs(frame.Timestamp - timestamp)

        if delta < minDelta then
            minDelta = delta
            closestFrame = frame
        end

        -- If we've gone past timestamp, stop searching
        if frame.Timestamp < timestamp then
            break
        end
    end

    return closestFrame and closestFrame.State or nil
end
```

---

### Hit Validation with Lag Compensation (Future)

**File:** `ServerScriptService/Services/WeaponHitService.lua` (to be implemented)

```lua
function WeaponHitService:ValidateHit(attacker, targetPlayer, hitData)
    -- Get attacker's ping (round-trip time)
    local attackerPing = attacker:GetNetworkPing()

    -- Calculate time when shot was fired on client
    local shotTimestamp = hitData.Timestamp  -- Client's tick() when shot

    -- Rewind target's position to shot time
    local targetStateAtHitTime = ServerReplicator:GetPlayerStateAtTime(
        targetPlayer,
        shotTimestamp
    )

    if not targetStateAtHitTime then
        -- No frame history available
        return false
    end

    -- Validate hit using rewound position
    local targetPosition = targetStateAtHitTime.Position
    local hitPosition = hitData.HitPosition

    local distance = (targetPosition - hitPosition).Magnitude
    local maxHitDistance = 5  -- studs (character size + tolerance)

    if distance > maxHitDistance then
        -- Hit too far from rewound position
        return false
    end

    return true  -- Valid hit
end
```

**Benefits:**
- Fair hit detection (accounts for network delay)
- Prevents "shoot around corners" exploits
- Validates client-reported hits against server state

---

## SERVER CORRECTION

### When to Correct (Future)

**Scenarios:**
1. Teleport violation (instant position change)
2. Vertical speed violation (flying hacks)

**What NOT to Correct:**
- Horizontal speed violations (too many false positives with sliding system)
- Timestamp violations (just reject update silently)

---

### Correction Event

**File:** `ReplicatedStorage/Modules/RemoteEvents.lua`

```lua
EVENT_DEFINITIONS = {
    -- ... other events

    {
        name = "ServerCorrection",
        description = "Server corrects client position (anti-cheat reconciliation)",
        unreliable = false,  -- MUST be reliable (critical event)
    },
}
```

**Note:** Event exists but is **not currently used** by any code.

---

### Sending Correction (Future)

**Server Side:**
```lua
function ServerReplicator:SendServerCorrection(player, correctedPosition, reason)
    LogService:Warn("ANTICHEAT", "Sending server correction", {
        Player = player.Name,
        Reason = reason,
        Position = correctedPosition,
    })

    RemoteEvents:FireClient("ServerCorrection", player, {
        Position = correctedPosition,
        Timestamp = tick(),
        Reason = reason,
    })

    -- Update player's cached position to corrected value
    local playerData = self.PlayerStates[player]
    if playerData and playerData.LastState then
        playerData.LastState.Position = correctedPosition
    end
end
```

---

### Receiving Correction (Future)

**Client Side:**
```lua
-- File: StarterPlayerScripts/Systems/Replication/ClientReplicator.lua
-- (Not currently implemented)

RemoteEvents:ConnectClient("ServerCorrection", function(data)
    LogService:Warn("REPLICATION", "Server correction received", {
        Reason = data.Reason,
        Position = data.Position,
    })

    local character = LocalPlayer.Character
    if not character or not character.PrimaryPart then
        return
    end

    -- Snap to corrected position (no interpolation)
    character.PrimaryPart.CFrame = CFrame.new(data.Position)

    -- Reset velocity (prevent continued movement)
    character.PrimaryPart.AssemblyLinearVelocity = Vector3.new(0, 0, 0)

    -- Clear any buffered inputs (prevent slide buffer, etc.)
    SlidingSystem:ClearSlideBuffer()

    -- Force grounded state check
    MovementStateManager:UpdateGrounded(true)
end)
```

---

## VIOLATION TRACKING & BANNING

### Violation Tracking (Future)

**Data Structure:**
```lua
-- File: ServerScriptService/Services/ServerReplicator.lua
-- (Not currently implemented)

ServerReplicator.ViolationCounts = {}  -- { [player] = { Teleport = 2, ... } }
ServerReplicator.ViolationTimestamps = {}  -- { [player] = { { Type = "Teleport", Time = 123.456 }, ... } }
```

**Recording Violations:**
```lua
function ServerReplicator:RecordViolation(player, violationType, data)
    -- Initialize tracking for player
    if not self.ViolationCounts[player] then
        self.ViolationCounts[player] = {}
        self.ViolationTimestamps[player] = {}
    end

    -- Increment count
    self.ViolationCounts[player][violationType] = (self.ViolationCounts[player][violationType] or 0) + 1

    -- Record timestamp
    table.insert(self.ViolationTimestamps[player], {
        Type = violationType,
        Time = tick(),
        Data = data,
    })

    -- Check if player should be kicked
    local totalViolations = 0
    for _, count in pairs(self.ViolationCounts[player]) do
        totalViolations = totalViolations + count
    end

    local maxViolations = 10  -- Configurable

    if totalViolations >= maxViolations then
        self:KickForViolations(player)
    end
end
```

---

### Kicking Players (Future)

**Implementation:**
```lua
function ServerReplicator:KickForViolations(player)
    LogService:Error("ANTICHEAT", "Kicking player for violations", {
        Player = player.Name,
        UserId = player.UserId,
        Violations = self.ViolationCounts[player],
    })

    -- Build kick message
    local violationSummary = {}
    for violationType, count in pairs(self.ViolationCounts[player]) do
        table.insert(violationSummary, string.format("%s: %d", violationType, count))
    end

    local kickMessage = string.format(
        "Anti-cheat violation detected.\n\nViolations:\n%s",
        table.concat(violationSummary, "\n")
    )

    -- Kick player
    player:Kick(kickMessage)
end
```

---

### Violation Decay (Future)

**Purpose:** Allow minor false positives without permanent ban

**Implementation:**
```lua
function ServerReplicator:DecayViolations()
    local decayTime = 60  -- 60 seconds
    local currentTime = tick()

    for player, timestamps in pairs(self.ViolationTimestamps) do
        -- Remove violations older than decayTime
        local newTimestamps = {}
        local violationCounts = {}

        for _, violation in ipairs(timestamps) do
            if currentTime - violation.Time < decayTime then
                table.insert(newTimestamps, violation)

                -- Recount violations
                violationCounts[violation.Type] = (violationCounts[violation.Type] or 0) + 1
            end
        end

        -- Update tracking
        self.ViolationTimestamps[player] = newTimestamps
        self.ViolationCounts[player] = violationCounts
    end
end

-- Run decay every 10 seconds (if implemented)
RunService.Heartbeat:Connect(function()
    if tick() - lastDecayTime > 10 then
        self:DecayViolations()
        lastDecayTime = tick()
    end
end)
```

---

## IMPLEMENTATION ROADMAP

### Phase 1: Core Infrastructure (Not Started)

**Tasks:**
- [ ] Implement violation tracking system
- [ ] Add server correction RemoteEvent handler on client
- [ ] Create kicking system with violation summaries
- [ ] Implement violation decay timer

**Estimated Effort:** 2-4 hours

---

### Phase 2: Teleport Detection (Not Started)

**Tasks:**
- [ ] Implement `ValidateTeleport()` function
- [ ] Add respawn/round-start exception handling
- [ ] Test with various movement scenarios
- [ ] Tune `TeleportDistanceThreshold` to avoid false positives

**Estimated Effort:** 1-2 hours

---

### Phase 3: Timestamp Validation (Not Started)

**Tasks:**
- [ ] Implement `ValidateTimestamp()` function
- [ ] Add future timestamp rejection
- [ ] Test with various network conditions
- [ ] Tune `MaxTimestampDrift` based on player ping distribution

**Estimated Effort:** 1 hour

---

### Phase 4: Vertical Speed Validation (Not Started)

**Tasks:**
- [ ] Implement `ValidateVerticalSpeed()` function
- [ ] Account for jumps, wall jumps, gravity, terminal velocity
- [ ] Test with wall jump chains and extreme scenarios
- [ ] Tune `MaxVerticalSpeed` to avoid false positives

**Estimated Effort:** 2-3 hours

---

### Phase 5: Advanced Speed Validation (Research Needed)

**⚠️ COMPLEX - REQUIRES CAREFUL DESIGN**

**Challenges:**
- Sliding speed: 45-65+ studs/s with gradual acceleration
- Airborne bonuses: +10 to +20 studs/s instant boost on landing
- Wall jumps: Instant velocity changes
- Slope multipliers: Speed varies by terrain angle
- Momentum preservation between movement states

**Possible Approaches:**
1. **Acceleration Rate Tracking**: Monitor acceleration over time instead of speed
2. **Movement State Simulation**: Server simulates expected speed based on client's movement state
3. **Statistical Analysis**: Track speed distribution and flag outliers
4. **Machine Learning**: Train model on legitimate gameplay data

**Estimated Effort:** 8-16+ hours (research, design, implementation, tuning)

**Recommendation:** Postpone until Phase 1-4 are stable and tested.

---

## TESTING & TUNING

### Test Scenarios (When Implemented)

**1. Normal Movement:**
```
- Walk around normally (should pass all validations)
- Sprint and slide (should pass all validations)
- Jump and wall jump (should pass all validations)
- Land with airborne bonuses (should pass all validations)
- Verify no false positives
```

**2. Teleport Exploits:**
```
- Artificially teleport client position (CFrame hack)
- Verify server detects and corrects
- Verify player is kicked after max violations
```

**3. Flying Exploits:**
```
- Artificially increase vertical velocity
- Verify server detects and corrects
- Verify player is kicked
```

**4. Timestamp Manipulation:**
```
- Send future timestamps (tick() + 10)
- Send very old timestamps (tick() - 10)
- Verify server rejects updates
```

---

### Monitoring (Future)

**Add analytics dashboard:**
```lua
function ServerReplicator:GetViolationStats()
    local stats = {
        TotalPlayers = 0,
        PlayersWithViolations = 0,
        ViolationsByType = {},
        KicksThisSession = 0,
    }

    for player, violations in pairs(self.ViolationCounts) do
        stats.TotalPlayers = stats.TotalPlayers + 1

        local hasViolations = false
        for violationType, count in pairs(violations) do
            if count > 0 then
                hasViolations = true
                stats.ViolationsByType[violationType] = (stats.ViolationsByType[violationType] or 0) + count
            end
        end

        if hasViolations then
            stats.PlayersWithViolations = stats.PlayersWithViolations + 1
        end
    end

    return stats
end
```

---

## CONCLUSION

This document provides a conceptual framework for implementing anti-cheat in the future. **No anti-cheat is currently active.** When implementing, prioritize:

1. **Low false positive rate** (< 1%)
2. **Teleport/flying detection first** (easier to validate)
3. **Extensive testing** before production deployment
4. **Gradual rollout** with monitoring and tuning

**Speed validation should be approached carefully** due to the complex movement physics. Consider alternative approaches beyond simple speed checks.
