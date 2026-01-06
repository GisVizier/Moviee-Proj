# ARCHITECTURE OVERVIEW

> **Purpose:** Master documentation providing a high-level overview of the entire game architecture, how systems connect, and development patterns.

---

## TABLE OF CONTENTS

1. [Project Overview](#project-overview)
2. [System Architecture Diagram](#system-architecture-diagram)
3. [Core Systems](#core-systems)
4. [Data Flow](#data-flow)
5. [Module Organization](#module-organization)
6. [Development Workflow](#development-workflow)
7. [Performance Considerations](#performance-considerations)
8. [Security & Anti-Cheat](#security--anti-cheat)

---

## PROJECT OVERVIEW

### What is This Project?

This is a high-performance Roblox FPS hero shooter featuring:
- **Custom character physics system** (no Humanoid dependency)
- **Client-authoritative movement** with server relay
- **Advanced movement mechanics** (sliding, wall jumping, sprinting)
- **60Hz network replication** using UnreliableRemoteEvent
- **Modern constraint-based physics** (VectorForce, AlignOrientation)

### Key Statistics

| Metric | Value | Notes |
|--------|-------|-------|
| **Total Files** | 138 Lua files | Organized across Services, Controllers, Systems, Utils |
| **Update Rate** | 60 Hz | Both client→server and server→clients |
| **Network Bandwidth** | ~2.4 KB/s per player | 40 bytes × 60 Hz (compressed) |
| **Max Players** | 20+ | Tested with 20 players = ~48 KB/s per client |
| **Physics System** | Modern Constraints | VectorForce + AlignOrientation |

### Technology Stack

- **Rojo 7.5.1** - Filesystem sync tool
- **Sera** - Buffer serialization library
- **UnreliableRemoteEvent** - High-frequency networking
- **Rokit/Aftman** - Tool management
- **Selene** - Lua linter

---

## SYSTEM ARCHITECTURE DIAGRAM

```
┌─────────────────────────────────────────────────────────────────┐
│                          CLIENT LAYER                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  ┌────────────────┐    ┌────────────────┐    ┌──────────────┐ │
│  │ InputManager   │───>│ CharacterCtrl  │───>│ Camera       │ │
│  │ (WASD, touch)  │    │ (orchestration)│    │ (first-person│ │
│  └────────────────┘    └────────────────┘    │  view)       │ │
│          │                      │             └──────────────┘ │
│          │                      │                              │
│          ↓                      ↓                              │
│  ┌────────────────┐    ┌────────────────┐    ┌──────────────┐ │
│  │ Movement State │    │ Sliding System │    │ Animation    │ │
│  │ Manager        │<───│ (physics)      │    │ Controller   │ │
│  └────────────────┘    └────────────────┘    └──────────────┘ │
│          │                      │                     │        │
│          │                      │                     │        │
│          ↓                      ↓                     ↓        │
│  ┌──────────────────────────────────────────────────────────┐ │
│  │              Physics Engine (VectorForce)                │ │
│  │        Root Part + AlignOrientation + Colliders          │ │
│  └──────────────────────────────────────────────────────────┘ │
│                               │                               │
│                               ↓                               │
│  ┌──────────────────────────────────────────────────────────┐ │
│  │       ClientReplicator (Send state to server 60Hz)       │ │
│  └──────────────────────────────────────────────────────────┘ │
└─────────────────────────────┬───────────────────────────────────┘
                              │ CharacterStateUpdate (40 bytes)
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│                          SERVER LAYER                           │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  ┌──────────────────────────────────────────────────────────┐ │
│  │       ServerReplicator (Receive & validate states)       │ │
│  │   - Frame history (lag compensation)                     │ │
│  │   - Anti-cheat validation (commented out)                │ │
│  │   - State caching for broadcast                          │ │
│  └──────────────────────────────────────────────────────────┘ │
│                               │                               │
│                               ↓                               │
│  ┌──────────────────────────────────────────────────────────┐ │
│  │   Broadcast to all clients (CharacterStateReplicated)    │ │
│  │   Batches up to 20 player states per packet (60Hz)       │ │
│  └──────────────────────────────────────────────────────────┘ │
│                                                                 │
│  ┌─────────────────┐    ┌──────────────┐    ┌──────────────┐ │
│  │ CharacterService│    │ WeaponHit    │    │ RigManager   │ │
│  │ (spawn/death)   │    │ Service      │    │ (visual rig) │ │
│  └─────────────────┘    └──────────────┘    └──────────────┘ │
└─────────────────────────────┬───────────────────────────────────┘
                              │ CharacterStateReplicated (batch)
                              ↓
┌─────────────────────────────────────────────────────────────────┐
│                    OTHER CLIENTS (Observers)                    │
├─────────────────────────────────────────────────────────────────┤
│                                                                 │
│  ┌──────────────────────────────────────────────────────────┐ │
│  │     RemoteReplicator (Receive other players' states)     │ │
│  │   - Interpolation & smoothing                            │ │
│  │   - Animation application                                │ │
│  │   - Position prediction                                  │ │
│  └──────────────────────────────────────────────────────────┘ │
└─────────────────────────────────────────────────────────────────┘
```

---

## CORE SYSTEMS

### 1. Character System
**Documentation:** [CHARACTER_SYSTEM.md](CHARACTER_SYSTEM.md)

**Purpose:** Manages character spawning, setup, and lifecycle

**Key Components:**
- **CharacterService** (server) - Spawns minimal Humanoid model
- **CharacterSetup** (client) - Welds parts, creates constraints, applies network ownership
- **CharacterLocations** - Centralized part accessor
- **CrouchUtils** - Collision state toggling

**Critical Pattern:**
```lua
-- Server MUST assign to player.Character for voice chat
player.Character = characterModel

-- Client MUST apply network ownership for smooth physics
CharacterUtils:ApplyNetworkOwnership(character, player)
```

---

### 2. Movement System
**Documentation:** [MOVEMENT_SYSTEMS.md](MOVEMENT_SYSTEMS.md)

**Purpose:** Handles all character movement mechanics

**Key Components:**
- **MovementStateManager** - State transitions (Walking → Sprinting → Sliding)
- **MovementUtils** - Physics application (VectorForce, AlignOrientation)
- **SlidingSystem** - Advanced slide mechanics with buffering
- **WallJumpUtils** - Wall detection and jump execution

**State Priority:**
```
Walking (1) < Sprinting (2) < Crouching (3) < Sliding (4)
```

---

### 3. Network Replication
**Documentation:** [NETWORK_REPLICATION.md](NETWORK_REPLICATION.md)

**Purpose:** Synchronizes character state across clients at 60Hz

**Key Components:**
- **ClientReplicator** - Sends local state to server
- **ServerReplicator** - Relays states to all clients
- **RemoteReplicator** - Interpolates other players
- **CompressionUtils** - Sera-based buffer serialization

**Data Flow:**
```
Client (simulate) → Server (validate & relay) → Other Clients (interpolate)
```

**Bandwidth:** 40 bytes × 60 Hz = ~2.4 KB/s per player

---

### 4. Input System
**Documentation:** (see below for quick reference)

**Purpose:** Multi-platform input handling

**Key Components:**
- **InputManager** - Keyboard/mouse/controller/touch detection
- **MobileControls** - Virtual thumbsticks and buttons
- **ControlsConfig** - Keybind configuration

**Supported Platforms:**
- PC (WASD + mouse)
- Mobile (touch + virtual controls)
- Controller (gamepad)

---

### 5. Camera System
**Documentation:** (see below for quick reference)

**Purpose:** First-person camera with smooth transitions

**Key Components:**
- **CameraController** - Mouse/controller look, crouch transitions
- **MouseLockManager** - Locks cursor to center

**Features:**
- Smooth crouch camera height transitions
- Configurable sensitivity and FOV
- Angle clamping (vertical: -80° to +80°)

---

### 6. Animation System
**Documentation:** (see below for quick reference)

**Purpose:** Manages character animations and replication

**Key Components:**
- **AnimationController** - Preloads and plays animations
- **AnimationConfig** - Animation IDs and enum (1-byte network replication)
- **RigRotationUtils** - Tilts rig to match terrain slope

**Animation Replication:**
- Sent as uint8 enum (1 byte) in CharacterState
- 95% bandwidth reduction vs string names

---

### 7. Health & Combat System
**Documentation:** (see below for quick reference)

**Purpose:** Humanoid-based health with weapon hit validation

**Key Components:**
- **HealthConfig** - Health values (MaxHealth = 150)
- **WeaponHitService** - Server-side damage validation
- **Humanoid.Died** - Death detection

**Critical Pattern:**
```lua
-- Apply damage via Humanoid
humanoid:TakeDamage(damage)

-- Track killer for scoreboard
humanoid:SetAttribute("LastDamageDealer", attackerUserId)
```

---

### 8. Configuration System
**Documentation:** (see below for quick reference)

**Purpose:** Centralized game settings

**Key Files:**
- **GameplayConfig** - Movement speeds, physics, sliding
- **ControlsConfig** - Input bindings, camera settings
- **ReplicationConfig** - Network rates, compression, anti-cheat
- **HealthConfig** - Health values, respawn delay
- **AnimationConfig** - Animation IDs and enums

**Access Pattern:**
```lua
local Config = require(Locations.Modules.Config)

Config.Gameplay.Character.WalkSpeed        -- 16
Config.Controls.Camera.MouseSensitivity    -- 0.4
Config.Replication.UpdateRates.ClientToServer  -- 60
```

---

## DATA FLOW

### Character Spawning Flow

```
1. Player joins game
       ↓
2. Server: CharacterService:SpawnCharacter()
   - Creates minimal Humanoid model (voice chat only)
   - player.Character = characterModel (CRITICAL!)
   - Fires CharacterSpawned event
       ↓
3. Client: CharacterSetup:OnCharacterSpawned()
   - Waits for Rig to be created
   - CrouchUtils:SetupLegacyWelds() (weld parts)
   - MovementUtils:SetupPhysicsConstraints() (VectorForce/AlignOrientation)
   - CharacterUtils:ApplyNetworkOwnership() (client control)
   - Fires CharacterSetupComplete event
       ↓
4. Client: Systems initialize
   - MovementStateManager, AnimationController, InputManager
   - Start physics update loop (RunService.Heartbeat)
   - Start state replication (60Hz to server)
       ↓
5. Character ready for gameplay
```

---

### Movement Update Flow (Every Frame)

```
1. Input detected (WASD, touch, controller)
       ↓
2. InputManager fires "Movement" callback
       ↓
3. CharacterController receives input
   - Calculates camera-relative movement direction
   - Checks movement state (Walking/Sprinting/Crouching/Sliding)
   - Gets speed for current state
       ↓
4. Apply physics
   - VectorForce.Force = direction × speed × MOVEMENT_FORCE
   - AlignOrientation.CFrame = camera rotation (Y-only)
       ↓
5. Roblox physics engine simulates (client-side)
       ↓
6. ClientReplicator sends state to server (60Hz)
   - Position, rotation, velocity, timestamp, etc.
   - Compressed to 40 bytes via Sera
       ↓
7. Server receives, caches, and broadcasts to all clients
       ↓
8. Other clients interpolate position (RemoteReplicator)
```

---

### Death & Respawn Flow

```
1. Death trigger (health = 0 OR fall off world)
       ↓
2. Humanoid.Died event fires on server
       ↓
3. Server: CharacterService:OnPlayerDeath()
   - Get killer from Humanoid attributes
   - Broadcast PlayerKilled to all clients
       ↓
4. All clients: Ragdoll dead character
   - RagdollSystem:RagdollCharacter()
   - FadeOutRagdoll() after delay
       ↓
5. Server waits RespawnDelay (0 seconds default)
       ↓
6. Server calls CharacterService:SpawnCharacter()
   - (Spawning flow repeats from beginning)
```

---

### Weapon Hit Flow

```
1. Client detects hit (raycast/hitbox)
       ↓
2. Client sends hit data to server
   - WeaponHitRequest RemoteEvent
   - Includes: attacker, target, damage, timestamp, etc.
       ↓
3. Server: WeaponHitService:ValidateAndProcessHit()
   - Validate weapon config exists
   - Validate hit timing (lag compensation via frame history)
   - Calculate damage with falloff
       ↓
4. Server: WeaponHitService:ApplyDamage()
   - humanoid:TakeDamage(damage)
   - Set attributes: LastDamageDealer, WasHeadshot
   - Fire PlayerHealthChanged to all clients
       ↓
5. If health = 0, trigger death flow (see above)
```

---

## MODULE ORGANIZATION

### Directory Structure

```
src/
├── ReplicatedStorage/
│   ├── Configs/                    # Configuration files
│   │   ├── GameplayConfig.lua      # Movement, physics, sliding
│   │   ├── ControlsConfig.lua      # Input, camera
│   │   ├── ReplicationConfig.lua   # Network settings
│   │   ├── HealthConfig.lua
│   │   └── AnimationConfig.lua
│   ├── Modules/
│   │   ├── Locations.lua           # ⚠️ CRITICAL: Path registry
│   │   ├── RemoteEvents.lua        # Centralized event management
│   │   └── Config.lua              # Config aggregator
│   ├── Systems/                    # Complex stateful systems
│   │   ├── Movement/
│   │   │   ├── MovementStateManager.lua
│   │   │   ├── MovementUtils.lua
│   │   │   ├── SlidingSystem.lua
│   │   │   └── WallJumpUtils.lua
│   │   ├── Character/
│   │   │   ├── CharacterUtils.lua
│   │   │   ├── CrouchUtils.lua
│   │   │   ├── RagdollSystem.lua
│   │   │   └── RigRotationUtils.lua
│   │   └── Core/
│   │       ├── LogService.lua
│   │       └── SoundManager.lua
│   └── Utils/                      # Pure utility functions
│       ├── ValidationUtils.lua
│       ├── MathUtils.lua
│       ├── CompressionUtils.lua
│       ├── CharacterLocations.lua
│       └── Sera/                   # Serialization library
│           ├── init.lua
│           └── Schemas.lua
├── ServerScriptService/
│   ├── Initializer.server.lua      # Server entry point
│   └── Services/
│       ├── CharacterService.lua    # Character spawning/death
│       ├── ServerReplicator.lua    # State broadcast
│       ├── WeaponHitService.lua    # Damage validation
│       ├── RigManager.lua          # Visual rig creation
│       └── NetworkOwnershipService.lua
├── ServerStorage/
│   └── Models/
│       └── Character.rbxmx         # Character template
└── StarterPlayerScripts/
    ├── Initializer.client.lua      # Client entry point
    ├── Controllers/
    │   ├── CharacterController.lua # Movement orchestration
    │   ├── CharacterSetup.lua      # Weld/physics setup
    │   ├── CameraController.lua    # First-person camera
    │   ├── InputManager.lua        # Multi-platform input
    │   └── AnimationController.lua # Animation playback
    └── Systems/
        └── Replication/
            ├── ClientReplicator.lua   # Send state to server
            └── RemoteReplicator.lua   # Receive other players
```

---

### Module Import Pattern

**⚠️ CRITICAL: Always use Locations registry to prevent hardcoded paths**

```lua
-- ✅ CORRECT - Uses Locations
local Locations = require(ReplicatedStorage.Modules.Locations)
local MovementUtils = require(Locations.Modules.Systems.Movement.MovementUtils)
local MathUtils = require(Locations.Modules.Utils.MathUtils)

-- ❌ WRONG - Hardcoded paths (breaks when files move)
local MovementUtils = require(ReplicatedStorage.Systems.Movement.MovementUtils)
```

**Why?**
- Prevents circular dependencies
- Single source of truth for module paths
- Easy refactoring (change path in one place)

---

### Systems vs Utils Pattern

| Category | Purpose | Examples | Characteristics |
|----------|---------|----------|-----------------|
| **Systems** | Complex stateful objects | SlidingSystem, MovementStateManager, RagdollSystem | - Require initialization<br>- Have internal state<br>- Use callbacks<br>- Complex logic |
| **Utils** | Pure utility functions | MathUtils, ValidationUtils, CompressionUtils | - No internal state<br>- Pure functions<br>- Reusable<br>- Simple helpers |

**When to use Systems:**
- Managing state over time
- Coordinating multiple components
- Complex lifecycle (init → update → cleanup)

**When to use Utils:**
- Mathematical calculations
- Data transformation
- Validation checks
- One-off operations

---

## DEVELOPMENT WORKFLOW

### Initial Setup

1. **Install tools via Rokit:**
   ```bash
   rokit install
   ```

2. **User runs Rojo server** (Claude never runs Rojo):
   - User handles all Rojo commands
   - Rojo auto-syncs files to Roblox Studio

3. **Open Roblox Studio** and connect to Rojo session

---

### Development Cycle

```
1. Edit Lua files in VS Code
       ↓
2. Rojo auto-syncs to Roblox Studio
       ↓
3. Test in Roblox Studio
       ↓
4. (Optional) Run Selene linter:
   selene src/
       ↓
5. Commit changes to git
```

---

### Adding New Features

**1. Character Movement Feature:**
```
a. Update GameplayConfig.lua (speeds, physics constants)
b. Add/modify system in Systems/Movement/
c. Update MovementStateManager if new state needed
d. Test in Studio
e. Document in MOVEMENT_SYSTEMS.md
```

**2. Network Event:**
```
a. Add to EVENT_DEFINITIONS in RemoteEvents.lua
   - Set unreliable = true for high-frequency
   - Set unreliable = false for critical events
b. Connect server-side handler in appropriate Service
c. Connect client-side handler in appropriate Controller
d. Test latency and packet loss scenarios
e. Document in NETWORK_REPLICATION.md
```

**3. Animation:**
```
a. Upload animation to Roblox
b. Add to AnimationConfig.Animations (ID, loop, weight)
c. Add to AnimationConfig.AnimationEnum (network replication)
d. Preload in AnimationController
e. Trigger via AnimationController:PlayStateAnimation()
```

---

### Code Review Checklist

- [ ] Uses Locations registry for imports (no hardcoded paths)
- [ ] Configs accessed via `Config.Gameplay.*`, `Config.Controls.*`, etc.
- [ ] RemoteEvents used for network communication (no direct instance creation)
- [ ] High-frequency events use UnreliableRemoteEvent
- [ ] Critical events use RemoteEvent (reliable)
- [ ] Character setup follows correct order (welds → constraints → ownership)
- [ ] VectorForce/AlignOrientation used (not BodyVelocity)
- [ ] Velocity read via AssemblyLinearVelocity (not set directly)
- [ ] Movement states transition via MovementStateManager
- [ ] Anti-cheat validation enabled for production (uncomment in ServerReplicator)

---

## PERFORMANCE CONSIDERATIONS

### Network Optimization

**1. Compression:**
- Position: 12 bytes (full precision)
- Rotation: 4 bytes (Y-only, full precision)
- Velocity: 12 bytes (full precision)
- Animation: 1 byte (enum instead of string = 95% reduction)
- **Total: 40 bytes per update**

**2. Delta Compression:**
```lua
-- Only send updates if position changed > 0.1 studs
if (newPosition - oldPosition).Magnitude < 0.1 then
    return  -- Skip update (idle players send 0 bytes/s)
end
```

**3. Batch Broadcasting:**
```lua
-- Send all player states in single packet
RemoteEvents:FireAllClients("CharacterStateReplicated", batch)
```

**Bandwidth Summary:**
- Idle player: **0 bytes/s** (delta compression)
- Moving player: **~2.4 KB/s** (40 bytes × 60 Hz)
- 20 players: **~48 KB/s per client** (receiving all states)

---

### CPU Optimization

**1. Raycast Caching:**
```lua
-- Cache ground detection results for 100ms
local cached = raycastCache[cacheKey]
if cached and (currentTime - cached.timestamp) < 0.1 then
    return cached.result
end
```

**2. Update Rate Limiting:**
```lua
-- Only update at configured rate (60Hz)
if (tick() - lastUpdate) < (1 / 60) then
    return  -- Too soon
end
```

**3. Part Optimization:**
```lua
-- Rig parts are massless and non-colliding (visual only)
part.Massless = true
part.CanCollide = false
```

---

### Memory Optimization

**1. Frame History Limiting:**
```lua
-- Only store last 60 frames (1 second at 60Hz)
if #frameHistory > 60 then
    table.remove(frameHistory, 1)  -- Remove oldest
end
```

**2. Cleanup on Disconnect:**
```lua
Players.PlayerRemoving:Connect(function(player)
    PlayerStates[player] = nil
    ViolationCounts[player] = nil
    -- ... other cleanup
end)
```

---

## SECURITY & ANTI-CHEAT

### Current State

**Status:** Anti-cheat infrastructure exists but **validation is commented out**

**Location:** `ServerScriptService/Services/ServerReplicator.lua`

---

### Planned Validations

**1. Speed Validation:**
```lua
local distance = (newPosition - oldPosition).Magnitude
local speed = distance / deltaTime

if speed > (MAX_SPEED * TOLERANCE) then
    -- Flag exploit + server correction
end
```

**2. Teleport Detection:**
```lua
if distance > TELEPORT_THRESHOLD and deltaTime < 0.1 then
    -- Flag teleport exploit
end
```

**3. Timestamp Validation:**
```lua
local timeDrift = math.abs(clientTimestamp - serverTime)
if timeDrift > MAX_TIMESTAMP_DRIFT then
    -- Reject update (clock manipulation)
end
```

**4. Vertical Speed Validation:**
```lua
local verticalSpeed = math.abs(newPosition.Y - oldPosition.Y) / deltaTime
if verticalSpeed > MAX_VERTICAL_SPEED then
    -- Flag flying exploit
end
```

---

### Integration Steps

**1. Uncomment validation in ServerReplicator:**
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

**2. Configure thresholds in ReplicationConfig:**
```lua
ReplicationConfig.AntiCheat = {
    MaxSpeed = 150,              -- Adjust based on gameplay (sliding = 45 studs/s)
    MaxVerticalSpeed = 100,      -- Jump velocity + gravity
    SpeedTolerance = 1.25,       -- 25% leniency for latency
    TeleportDistanceThreshold = 100,
    MaxTimestampDrift = 2,       -- 2 seconds max clock drift
}
```

**3. Implement violation tracking:**
```lua
self.ViolationCounts[player] = (self.ViolationCounts[player] or 0) + 1

if self.ViolationCounts[player] > MAX_VIOLATIONS then
    player:Kick("Anti-cheat violation: " .. reason)
end
```

**4. Add logging:**
```lua
LogService:Warn("ANTICHEAT", "Violation detected", {
    Player = player.Name,
    Type = violationType,
    Value = violationValue,
    Threshold = threshold,
})
```

---

### Lag Compensation

**Purpose:** Validate hits at the time the client fired (account for network delay)

**Implementation:**
```lua
-- Server stores frame history (last 1 second of positions)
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

-- Rewind player position for hit validation
function WeaponHitService:ValidateHit(attacker, target, hitData)
    -- Get target's position at time of shot (account for ping)
    local targetStateAtHitTime = ServerReplicator:GetPlayerStateAtTime(
        target,
        hitData.Timestamp
    )

    -- Validate hit using rewound position
    if self:IsHitValid(hitData, targetStateAtHitTime) then
        self:ApplyDamage(target, damage, isHeadshot, attacker)
    end
end
```

---

## QUICK REFERENCE

### Common Tasks

**Spawn Character:**
```lua
CharacterService:SpawnCharacter(player, spawnCFrame)
```

**Change Movement State:**
```lua
MovementStateManager:TransitionTo(States.Sliding, { Direction = dir })
```

**Fire Network Event:**
```lua
RemoteEvents:FireServer("EventName", arg1, arg2, ...)
RemoteEvents:FireClient("EventName", player, arg1, arg2, ...)
```

**Access Config:**
```lua
local speed = Config.Gameplay.Character.WalkSpeed
local sensitivity = Config.Controls.Camera.MouseSensitivity
```

**Apply Physics Force:**
```lua
VectorForce.Force = direction * speed * MOVEMENT_FORCE
AlignOrientation.CFrame = CFrame.Angles(0, cameraYAngle, 0)
```

---

### Critical Patterns

**1. Character Setup Order:**
```
Welds → Physics Constraints → Network Ownership → System Init
```

**2. Network Event Types:**
```
High-frequency (60Hz): UnreliableRemoteEvent
Critical (death, damage): RemoteEvent (reliable)
```

**3. Movement State Priority:**
```
Walking < Sprinting < Crouching < Sliding
```

**4. Velocity Handling:**
```
READ: primaryPart.AssemblyLinearVelocity
WRITE: vectorForce.Force (never set velocity directly)
```

---

## DOCUMENTATION INDEX

| Document | Purpose | Key Topics |
|----------|---------|------------|
| **CHARACTER_SYSTEM.md** | Character lifecycle | Spawning, setup, welds, network ownership, death/respawn |
| **NETWORK_REPLICATION.md** | State synchronization | Compression, Sera, UnreliableRemoteEvent, interpolation, anti-cheat |
| **MOVEMENT_SYSTEMS.md** | Movement mechanics | States, physics, sliding, wall jumping, ground detection |
| **WEAPON_SYSTEM_SETUP.md** | Weapon implementation | Hit validation, damage, weapon configs |
| **SERA_INTEGRATION.md** | Serialization library | Schemas, buffer usage, performance |
| **ARCHITECTURE_OVERVIEW.md** | Master overview | System diagrams, data flow, patterns |

---

## ONBOARDING NEW DEVELOPERS

### Reading Order

1. **Start here:** ARCHITECTURE_OVERVIEW.md (this document)
2. **Character basics:** CHARACTER_SYSTEM.md
3. **Movement mechanics:** MOVEMENT_SYSTEMS.md
4. **Networking:** NETWORK_REPLICATION.md
5. **Weapons:** WEAPON_SYSTEM_SETUP.md (if working on combat)

### First Tasks

1. Read ARCHITECTURE_OVERVIEW.md (understand overall system)
2. Read CHARACTER_SYSTEM.md (understand character lifecycle)
3. Set up local environment (Rojo + Rokit)
4. Spawn a character in Studio (observe setup flow)
5. Add a debug print to CharacterController:UpdatePhysics()
6. Read MOVEMENT_SYSTEMS.md (understand movement flow)
7. Implement a simple movement modification (e.g., change walk speed)

### Common Mistakes to Avoid

- ❌ Hardcoding module paths (use Locations registry)
- ❌ Setting velocity directly (use VectorForce)
- ❌ Using RemoteEvent for high-frequency updates (use UnreliableRemoteEvent)
- ❌ Forgetting `player.Character = characterModel` on server
- ❌ Skipping network ownership setup
- ❌ Not following weld → constraints → ownership order

