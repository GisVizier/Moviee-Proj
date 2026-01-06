# CHARACTER SYSTEM DOCUMENTATION

> **Purpose:** Complete documentation of the custom character spawning, setup, and management system.

---

## TABLE OF CONTENTS

1. [System Overview](#system-overview)
2. [Character Spawning Flow](#character-spawning-flow)
3. [Character Model Structure](#character-model-structure)
4. [Client-Side Setup](#client-side-setup)
5. [Network Ownership](#network-ownership)
6. [Death and Respawn](#death-and-respawn)
7. [Critical Implementation Patterns](#critical-implementation-patterns)

---

## SYSTEM OVERVIEW

This project uses a **fully custom character system** that replaces Roblox's default Humanoid-based physics with modern constraints and client-side physics.

### Key Architecture Principles

- **Server creates minimal Humanoid model** (voice chat recognition only)
- **Client handles ALL physics** via VectorForce/AlignOrientation
- **Server relays positions** for other clients (no server-side simulation)
- **Network ownership is client-side** for smooth responsive movement

### Why Custom Characters?

1. **Performance:** Client-side physics = no server bottleneck
2. **Responsiveness:** No network round-trip for movement
3. **Flexibility:** Custom collision states (crouch, slide, etc.)
4. **Modern Constraints:** VectorForce > deprecated BodyVelocity

---

## CHARACTER SPAWNING FLOW

### Server-Side Spawning
**File:** `ServerScriptService/Services/CharacterService.lua`

#### Function: `CharacterService:SpawnCharacter(player, spawnLocation)`

**Purpose:** Creates minimal Humanoid model for voice chat recognition

**Steps:**
```lua
1. Clone character template parts (Humanoid, HumanoidRootPart, Head)
2. Create Model container with player's name
3. Position at spawn location
4. Set Anchored = true (server doesn't simulate physics)
5. ⚠️ CRITICAL: player.Character = characterModel
6. Track in CharacterService.ActiveCharacters[player]
7. Fire CharacterSpawned RemoteEvent to client
```

**Code Pattern:**
```lua
function CharacterService:SpawnCharacter(player, spawnLocation)
    -- Clone minimal Humanoid parts from template
    local characterModel = Instance.new("Model")
    characterModel.Name = player.Name

    local humanoid = characterTemplate.Humanoid:Clone()
    local humanoidRootPart = characterTemplate.HumanoidRootPart:Clone()
    local head = characterTemplate.Head:Clone()

    -- Set anchored (server doesn't simulate)
    humanoidRootPart.Anchored = true
    head.Anchored = true

    humanoidRootPart.Parent = characterModel
    head.Parent = characterModel
    humanoid.Parent = characterModel

    -- ⚠️ CRITICAL: Required for Roblox voice chat recognition
    player.Character = characterModel

    -- Position at spawn
    characterModel:SetPrimaryPartCFrame(spawnLocation)
    characterModel.Parent = workspace

    -- Track server-side
    self.ActiveCharacters[player] = characterModel

    -- Notify client to begin setup
    RemoteEvents:FireClient("CharacterSpawned", player, {
        SpawnPosition = spawnLocation.Position,
        Timestamp = tick(),
    })
end
```

**Why Anchored = true?**
- Server doesn't simulate physics (client handles movement)
- Prevents server-side collisions/forces
- Positions updated by client replication only

---

### Client-Side Setup
**File:** `StarterPlayerScripts/Controllers/CharacterSetup.lua`

#### Function: `CharacterSetup:OnCharacterSpawned(data)`

**Purpose:** Receives spawn notification and orchestrates full character setup

**Steps:**
```lua
1. Wait for character model to replicate from server
2. Wait for Rig to be created by RigManager (in workspace.Rigs)
3. Call CrouchUtils:SetupLegacyWelds() - weld all parts together
4. Call MovementUtils:SetupPhysicsConstraints() - create VectorForce/AlignOrientation
5. Call CharacterUtils:ApplyNetworkOwnership() - give client control
6. Initialize MovementStateManager, AnimationController, etc.
7. Fire CharacterSetupComplete to server
```

**Code Example:**
```lua
function CharacterSetup:OnCharacterSpawned(data)
    local character = LocalPlayer.Character

    -- Wait for Rig to exist (created by RigManager)
    local rig = character:WaitForChild("Rig", 5)
    if not rig then
        LogService:Warn("CHARACTER_SETUP", "Rig not created in time")
        return
    end

    -- 1. Setup welds (connect all parts to Root)
    CrouchUtils:SetupLegacyWelds(character)

    -- 2. Setup physics constraints (VectorForce, AlignOrientation)
    local primaryPart = character.PrimaryPart
    local alignOrientation, vectorForce = MovementUtils:SetupPhysicsConstraints(primaryPart)

    -- Store references
    self.AlignOrientation = alignOrientation
    self.VectorForce = vectorForce

    -- 3. Apply network ownership (give client control)
    CharacterUtils:ApplyNetworkOwnership(character, LocalPlayer)

    -- 4. Initialize systems
    MovementStateManager:Initialize(character)
    AnimationController:Initialize(character)

    -- 5. Notify server setup is complete
    RemoteEvents:FireServer("CharacterSetupComplete")
end
```

---

## CHARACTER MODEL STRUCTURE

### Template Location
**Path:** `ServerStorage/Models/Character.rbxmx`

### Hierarchy
```
Character (Model)
├── Collider (Model) ────────────── Collision detection system
│   ├── UncrouchCheck (Model) ──── Standing collision check
│   │   ├── CollisionBody (Part)
│   │   └── CollisionHead (Part)
│   ├── Crouch (Model) ──────────── Crouched collision geometry
│   │   ├── CrouchBody (Part)
│   │   ├── CrouchHead (Part)
│   │   └── CrouchFace (Part)
│   └── Default (Model) ─────────── Standing collision geometry
│       ├── Body (Part)
│       ├── Feet (Part) ─────────── Ground detection raycast origin
│       ├── Head (Part) ─────────── Camera attachment point
│       └── Face (Part)
├── Root (Part) ─────────────────── PRIMARY PART (physics)
├── Rig (Model) ─────────────────── R6 visual rig (cosmetics/animations)
│   ├── Head (Part)
│   ├── Torso (Part) ────────────── Motor6D connections
│   ├── Left Arm, Right Arm (Parts)
│   ├── Left Leg, Right Leg (Parts)
│   ├── HumanoidRootPart (Part)
│   ├── Humanoid ────────────────── Optional (animations only)
│   └── BodyColors
├── HumanoidRootPart (Part) ─────── Voice chat recognition
├── Head (Part) ─────────────────── Voice chat recognition
└── Humanoid ────────────────────── Voice chat recognition
```

### Part Roles

| Part | Purpose | Properties |
|------|---------|-----------|
| **Root** | Primary physics part | VectorForce, AlignOrientation attached |
| **Collider/Default/** | Standing collision | CanCollide = true, Anchored = false |
| **Collider/Crouch/** | Crouched collision | CanCollide = true (when crouched) |
| **Collider/UncrouchCheck/** | Uncrouch validation | Used to detect ceiling clearance |
| **Rig/** | Visual representation | Massless = true, CanCollide = false |
| **Humanoid (direct child)** | Voice chat only | Server anchored = true |

### Critical Part References

**File:** `ReplicatedStorage/Utils/CharacterLocations.lua`

```lua
-- Primary physics part
CharacterLocations:GetRoot(character)  -- Returns Root part (PrimaryPart)

-- Collision parts
CharacterLocations:GetBody(character)  -- Default/Body
CharacterLocations:GetFeet(character)  -- Default/Feet (ground detection origin)
CharacterLocations:GetHead(character)  -- Default/Head (camera attachment)

-- Crouch collision
CharacterLocations:GetCrouchBody(character)  -- Crouch/CrouchBody
CharacterLocations:GetCrouchHead(character)  -- Crouch/CrouchHead

-- Uncrouch check
CharacterLocations:GetCollisionBody(character)  -- UncrouchCheck/CollisionBody
CharacterLocations:GetCollisionHead(character)  -- UncrouchCheck/CollisionHead

-- Visual rig
CharacterLocations:GetRig(character)  -- Rig model (R6)

-- Voice chat (direct children)
CharacterLocations:GetHumanoidRootPart(character)  -- HumanoidRootPart
CharacterLocations:GetHumanoidInstance(character)  -- Humanoid
```

---

## CLIENT-SIDE SETUP

### Step 1: Weld Setup
**File:** `ReplicatedStorage/Systems/Character/CrouchUtils.lua`

#### Function: `CrouchUtils:SetupLegacyWelds(character)`

**Purpose:** Welds all parts to Root so they move together

**Welds Created:**
```lua
-- Collider parts → Root
Body WeldConstraint → Root
Feet WeldConstraint → Root
Head WeldConstraint → Root (Default)
CrouchBody WeldConstraint → Root
CrouchHead WeldConstraint → Root

-- Rig → Root (with offset)
Rig.HumanoidRootPart WeldConstraint → Root
  Part0 = Rig.HumanoidRootPart
  Part1 = Root
  C0 = CFrame.new(0, -0.5, 0)  -- Offset so Rig aligns visually

-- Voice chat parts → stay anchored (no welds needed)
```

**Code Pattern:**
```lua
function CrouchUtils:SetupLegacyWelds(character)
    local root = CharacterLocations:GetRoot(character)

    -- Weld Collider parts
    local function weldToRoot(part, name)
        local weld = Instance.new("WeldConstraint")
        weld.Name = name
        weld.Part0 = part
        weld.Part1 = root
        weld.Parent = part
        return weld
    end

    -- Weld standing collision parts
    weldToRoot(CharacterLocations:GetBody(character), "BodyWeld")
    weldToRoot(CharacterLocations:GetFeet(character), "FeetWeld")
    weldToRoot(CharacterLocations:GetHead(character), "HeadWeld")

    -- Weld crouch collision parts
    weldToRoot(CharacterLocations:GetCrouchBody(character), "CrouchBodyWeld")
    weldToRoot(CharacterLocations:GetCrouchHead(character), "CrouchHeadWeld")

    -- Weld Rig with offset
    local rig = CharacterLocations:GetRig(character)
    if rig then
        local rigWeld = Instance.new("WeldConstraint")
        rigWeld.Name = "RigWeld"
        rigWeld.Part0 = rig.HumanoidRootPart
        rigWeld.Part1 = root
        rigWeld.Parent = rig.HumanoidRootPart
    end

    -- Make Rig parts massless and non-colliding
    for _, part in ipairs(rig:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Massless = true
            part.CanCollide = false
        end
    end
end
```

**Why Welds?**
- Root is the only physics part (VectorForce/AlignOrientation)
- All other parts move with Root via welds
- Prevents parts from drifting apart

---

### Step 2: Physics Constraints
**File:** `ReplicatedStorage/Systems/Movement/MovementUtils.lua`

#### Function: `MovementUtils:SetupPhysicsConstraints(primaryPart)`

**Purpose:** Creates modern constraints for movement and rotation

**Constraints Created:**

1. **VectorForce** (horizontal movement)
   - `Force = Vector3` (updated every frame)
   - `RelativeTo = Enum.ActuatorRelativeTo.World`
   - `ApplyAtCenterOfMass = true`

2. **AlignOrientation** (character rotation)
   - `CFrame = camera direction` (updated every frame)
   - `Mode = OneAttachment`
   - `MaxTorque = 40000` (high for snappy rotation)
   - `Responsiveness = 15` (smooth but fast)
   - `RigidityEnabled = false`

**Code Pattern:**
```lua
function MovementUtils:SetupPhysicsConstraints(primaryPart)
    -- Create attachments for constraints
    local movementAttachment = Instance.new("Attachment")
    movementAttachment.Name = "MovementAttachment"
    movementAttachment.Parent = primaryPart

    local rotationAttachment = Instance.new("Attachment")
    rotationAttachment.Name = "RotationAttachment"
    rotationAttachment.Parent = primaryPart

    -- Create VectorForce (movement)
    local vectorForce = Instance.new("VectorForce")
    vectorForce.Name = "MovementForce"
    vectorForce.Attachment0 = movementAttachment
    vectorForce.Force = Vector3.new(0, 0, 0)  -- Initialized to zero
    vectorForce.RelativeTo = Enum.ActuatorRelativeTo.World
    vectorForce.ApplyAtCenterOfMass = true
    vectorForce.Parent = primaryPart

    -- Create AlignOrientation (rotation)
    local alignOrientation = Instance.new("AlignOrientation")
    alignOrientation.Name = "CharacterRotation"
    alignOrientation.Attachment0 = rotationAttachment
    alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
    alignOrientation.CFrame = CFrame.new()  -- Updated every frame
    alignOrientation.MaxTorque = Config.Gameplay.Character.MaxRotationTorque  -- 40000
    alignOrientation.Responsiveness = Config.Gameplay.Character.RotationResponsiveness  -- 15
    alignOrientation.RigidityEnabled = false
    alignOrientation.Parent = primaryPart

    return alignOrientation, vectorForce
end
```

**Movement Update Pattern:**
```lua
-- Every frame in CharacterController
function CharacterController:UpdatePhysics()
    local movementDirection = self:CalculateMovementDirection()

    -- Apply horizontal force (VectorForce)
    self.VectorForce.Force = movementDirection * MOVEMENT_FORCE

    -- Apply rotation (AlignOrientation)
    local cameraYAngle = CameraController.AngleY
    self.AlignOrientation.CFrame = CFrame.Angles(0, cameraYAngle, 0)
end
```

---

### Step 3: Network Ownership
**File:** `ReplicatedStorage/Systems/Character/CharacterUtils.lua`

#### Function: `CharacterUtils:ApplyNetworkOwnership(character, player)`

**Purpose:** Gives client control of all character parts for smooth physics

**Parts Given to Client:**
```lua
-- All Collider parts
for _, part in ipairs(character.Collider:GetDescendants()) do
    if part:IsA("BasePart") then
        part:SetNetworkOwner(player)
    end
end

-- All Rig parts
for _, part in ipairs(character.Rig:GetDescendants()) do
    if part:IsA("BasePart") then
        part:SetNetworkOwner(player)
    end
end

-- Root part
character.PrimaryPart:SetNetworkOwner(player)

-- Humanoid parts stay anchored (no ownership needed)
```

**Why Network Ownership?**
- Client simulates physics locally (instant response)
- No network round-trip for movement
- Position synced to server via CharacterStateUpdate events

**Code Pattern:**
```lua
function CharacterUtils:ApplyNetworkOwnership(character, player)
    local function setOwnership(part)
        pcall(function()
            part:SetNetworkOwner(player)
        end)
    end

    -- Root part
    setOwnership(character.PrimaryPart)

    -- Collider parts
    for _, part in ipairs(character.Collider:GetDescendants()) do
        if part:IsA("BasePart") then
            setOwnership(part)
        end
    end

    -- Rig parts
    local rig = character:FindFirstChild("Rig")
    if rig then
        for _, part in ipairs(rig:GetDescendants()) do
            if part:IsA("BasePart") then
                setOwnership(part)
            end
        end
    end
end
```

---

## NETWORK OWNERSHIP

### Why Client-Side Physics?

**Benefits:**
1. **Instant Response:** No waiting for server round-trip
2. **Smooth Movement:** Client predicts movement locally
3. **Server Performance:** Server only relays positions (no simulation)

**Trade-offs:**
1. **Security:** Client can send fake positions (needs anti-cheat)
2. **Synchronization:** Positions must be constantly replicated

### Ownership Diagram

```
┌──────────────────────────────────────────────────┐
│ CLIENT (Owner)                                   │
│                                                  │
│  1. Input detected (WASD, Space, etc.)          │
│  2. VectorForce applied to Root                 │
│  3. Roblox physics simulates locally            │
│  4. Position/velocity read from Root            │
│  5. Send CharacterStateUpdate to server (60Hz)  │
│                                                  │
└──────────────────────────────────────────────────┘
                    ↓
┌──────────────────────────────────────────────────┐
│ SERVER (Relay)                                   │
│                                                  │
│  1. Receive CharacterStateUpdate from client    │
│  2. (Optional) Validate position/speed          │
│  3. Cache state for broadcast                   │
│  4. Broadcast CharacterStateReplicated (60Hz)   │
│                                                  │
└──────────────────────────────────────────────────┘
                    ↓
┌──────────────────────────────────────────────────┐
│ OTHER CLIENTS (Observers)                        │
│                                                  │
│  1. Receive CharacterStateReplicated            │
│  2. Interpolate other players' positions        │
│  3. Apply animations/visual states              │
│                                                  │
└──────────────────────────────────────────────────┘
```

---

## DEATH AND RESPAWN

### Death Detection

**Client-Side Fall Death:**
```lua
-- File: StarterPlayerScripts/Controllers/CharacterController.lua

function CharacterController:CheckDeathThreshold()
    local primaryPart = self.PrimaryPart
    if primaryPart.Position.Y < Config.Gameplay.Character.DeathYThreshold then
        -- Set health to 0 (triggers Humanoid.Died event)
        local humanoid = CharacterLocations:GetHumanoidInstance(self.Character)
        humanoid.Health = 0

        -- Notify server
        RemoteEvents:FireServer("PlayerDied", {
            Position = primaryPart.Position,
            Reason = "FallOffWorld",
            Timestamp = tick(),
        })
    end
end
```

**Server-Side Death Handling:**
```lua
-- File: ServerScriptService/Services/CharacterService.lua

function CharacterService:SetupHumanoid(player, character)
    local humanoid = character.Humanoid

    -- Connect death event
    humanoid.Died:Connect(function()
        self:OnPlayerDeath(player)
    end)
end

function CharacterService:OnPlayerDeath(player, deathData)
    local character = self:GetCharacter(player)

    -- Get killer from Humanoid attributes (set by WeaponHitService)
    local humanoid = character.Humanoid
    local killerUserId = humanoid:GetAttribute("LastDamageDealer")
    local wasHeadshot = humanoid:GetAttribute("WasHeadshot")

    -- Broadcast death to all clients
    RemoteEvents:FireAllClients("PlayerKilled", {
        DeadPlayer = player,
        Killer = killerUserId and Players:GetPlayerByUserId(killerUserId) or nil,
        Reason = deathData and deathData.Reason or "Combat",
        Headshot = wasHeadshot,
    })

    -- Trigger ragdoll on clients
    -- (Clients listen to PlayerKilled and ragdoll locally)

    -- Wait respawn delay
    task.wait(Config.Health.Player.RespawnDelay)

    -- Respawn
    self:SpawnCharacter(player)
end
```

### Respawn Flow

```
1. Death detected (health = 0 OR fall off world)
       ↓
2. Humanoid.Died event fires on server
       ↓
3. Server broadcasts PlayerKilled to all clients
       ↓
4. Clients ragdoll the dead character locally
       ↓
5. Server waits RespawnDelay (0 seconds default)
       ↓
6. Server calls CharacterService:SpawnCharacter()
       ↓
7. (Character spawning flow repeats from beginning)
```

---

## CRITICAL IMPLEMENTATION PATTERNS

### ⚠️ Character Assignment (REQUIRED)

**Always assign to `player.Character` on server:**
```lua
-- ✅ CORRECT
player.Character = characterModel

-- ❌ WRONG (character won't be recognized by Roblox systems)
-- (not assigning at all)
```

**Why?**
- Roblox voice chat requires `player.Character` to be set
- Other Roblox systems expect this assignment
- Without it, voice chat won't attach to the character

---

### ⚠️ Part Anchoring

**Server Parts:**
```lua
-- Voice chat parts on server are ALWAYS anchored
HumanoidRootPart.Anchored = true
Head.Anchored = true
```

**Client Parts:**
```lua
-- Root is the ONLY unanchored part with physics
Root.Anchored = false

-- All Collider parts are unanchored (welded to Root)
Body.Anchored = false
Feet.Anchored = false
Head.Anchored = false

-- Rig parts are unanchored (welded to Root)
Rig.HumanoidRootPart.Anchored = false
```

---

### ⚠️ Physics Constraint Updates

**Never set CFrame/Velocity directly during movement:**
```lua
-- ❌ WRONG - breaks physics
primaryPart.CFrame = newCFrame
primaryPart.Velocity = newVelocity

-- ✅ CORRECT - use constraints
vectorForce.Force = movementDirection * MOVEMENT_FORCE
alignOrientation.CFrame = CFrame.Angles(0, cameraYAngle, 0)

-- ✅ CORRECT - read velocity (don't set)
local currentVelocity = primaryPart.AssemblyLinearVelocity
```

---

### ⚠️ Setup Order

**Always follow this order:**
```
1. Server creates character → fires CharacterSpawned
2. Client receives CharacterSpawned
3. Client waits for Rig to replicate
4. Client calls CrouchUtils:SetupLegacyWelds()
5. Client calls MovementUtils:SetupPhysicsConstraints()
6. Client calls CharacterUtils:ApplyNetworkOwnership()
7. Client initializes systems (MovementStateManager, AnimationController, etc.)
8. Client fires CharacterSetupComplete
```

**Never skip steps or reorder!**

---

### ⚠️ Network Ownership Timing

**Apply network ownership AFTER welds and constraints:**
```lua
-- ✅ CORRECT ORDER
CrouchUtils:SetupLegacyWelds(character)
MovementUtils:SetupPhysicsConstraints(primaryPart)
CharacterUtils:ApplyNetworkOwnership(character, player)  -- LAST

-- ❌ WRONG ORDER (ownership before constraints)
CharacterUtils:ApplyNetworkOwnership(character, player)
CrouchUtils:SetupLegacyWelds(character)  -- Won't work properly
```

---

## TROUBLESHOOTING

### Character doesn't move
- ✅ Check VectorForce exists on Root
- ✅ Check network ownership is set to client
- ✅ Check Root is not anchored
- ✅ Check welds are properly created

### Character falls through floor
- ✅ Check Collider parts have CanCollide = true
- ✅ Check Collider parts are welded to Root
- ✅ Check Default collision parts are enabled (not Crouch parts)

### Character rotates incorrectly
- ✅ Check AlignOrientation exists on Root
- ✅ Check AlignOrientation.CFrame is updated every frame
- ✅ Check camera angle is being read correctly

### Voice chat doesn't work
- ✅ Check `player.Character` is assigned on server
- ✅ Check Humanoid, HumanoidRootPart, Head exist as direct children
- ✅ Check Humanoid parts are parented to workspace

---

## ANTI-CHEAT INTEGRATION NOTES

### Current State
Position validation is **commented out** in `ServerReplicator.lua` but infrastructure exists.

### Planned Validations

1. **Speed Validation:**
   ```lua
   local distance = (newPosition - oldPosition).Magnitude
   local maxDistance = MAX_SPEED * deltaTime * TOLERANCE

   if distance > maxDistance then
       LogService:Warn("ANTICHEAT", "Speed exploit detected", {
           Player = player,
           Speed = distance / deltaTime,
           MaxSpeed = MAX_SPEED,
       })

       -- Server correction
       RemoteEvents:FireClient("ServerCorrection", player, {
           Position = lastValidPosition,
           Timestamp = tick(),
       })
   end
   ```

2. **Teleport Detection:**
   ```lua
   if distance > TELEPORT_THRESHOLD then
       LogService:Warn("ANTICHEAT", "Teleport detected", {
           Player = player,
           Distance = distance,
       })

       -- Kick or correct
   end
   ```

3. **Timestamp Validation:**
   ```lua
   local timeDrift = math.abs(clientTimestamp - serverTime)
   if timeDrift > MAX_TIMESTAMP_DRIFT then
       -- Reject update
   end
   ```

### Integration Steps

1. Uncomment validation in `ServerReplicator:ProcessCharacterStateUpdate()`
2. Configure thresholds in `ReplicationConfig.AntiCheat`
3. Implement `ServerCorrection` event handler on client
4. Add logging/banning for repeat offenders

