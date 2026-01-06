# ANIMATION & RAGDOLL SYSTEMS DOCUMENTATION

> **Purpose:** Complete documentation of the animation system, ragdoll mechanics, and visual rig management.

---

## TABLE OF CONTENTS

1. [System Overview](#system-overview)
2. [Animation Controller](#animation-controller)
3. [Animation Configuration](#animation-configuration)
4. [Animation Replication](#animation-replication)
5. [Rig Management](#rig-management)
6. [Ragdoll System](#ragdoll-system)
7. [Rig Rotation & Tilting](#rig-rotation--tilting)

---

## SYSTEM OVERVIEW

### Animation Architecture

This project uses a **dual-rig system**:

1. **Physics Character** - Root + Collider parts (handles movement)
2. **Visual Rig** - R6 rig model (handles animations)

**Why Separated?**
- Physics is client-authoritative (Root part)
- Visuals are cosmetic (Rig can ragdoll without affecting gameplay)
- Animations play on visual rig only

### Animation vs Ragdoll

| State | Visual Rig | Physics Character | Animations |
|-------|------------|-------------------|-----------|
| **Alive** | Motor6Ds active | VectorForce active | Playing |
| **Dead (Ragdoll)** | BallSocketConstraints | VectorForce inactive | Stopped |
| **Respawning** | Destroyed, new created | Reset | Restarted |

---

## ANIMATION CONTROLLER

**File:** `StarterPlayerScripts/Controllers/AnimationController.lua` (400+ lines)

### Purpose

- Preload all animations on character spawn
- Play animations based on movement state
- Manage animation transitions (fade in/out)
- Track current animation for network replication
- Handle directional animations (forward, left, right, backward)

### Animation Layers

```lua
AnimationController.Layers = {
    State = {
        Current = nil,    -- Current state animation (Walk, Crouch, Slide)
        Priority = 1,     -- Lowest priority
    },
    Idle = {
        Current = nil,    -- Idle animations (IdleStanding, IdleCrouching)
        Priority = 2,
    },
    Airborne = {
        Current = nil,    -- Jump, Falling animations
        Priority = 3,
    },
    Action = {
        Current = nil,    -- Attack, Reload, etc.
        Priority = 4,     -- Highest priority
    },
}
```

**Layer Priority:**
- Higher priority animations override lower priority
- Action animations (Attack) play over State animations (Walk)
- Multiple layers can play simultaneously with blending

---

### Animation Preloading

**Purpose:** Load all animations on spawn to prevent lag during gameplay

```lua
function AnimationController:PreloadAnimations()
    local animator = self:GetAnimator()
    if not animator then
        LogService:Warn("ANIMATION", "No Animator found")
        return
    end

    -- Load all animations from AnimationConfig
    for animationName, animConfig in pairs(AnimationConfig.Animations) do
        local anim = Instance.new("Animation")
        anim.AnimationId = animConfig.Id
        anim.Name = animationName

        -- Load animation track
        local track = animator:LoadAnimation(anim)

        -- Configure track
        track.Looped = animConfig.Loop or false
        track.Priority = animConfig.Priority or Enum.AnimationPriority.Core

        -- Store track
        self.LoadedTracks[animationName] = track

        LogService:Debug("ANIMATION", "Preloaded animation", {
            Name = animationName,
            Id = animConfig.Id,
        })
    end
end
```

**When Called:**
- On character spawn (CharacterSetup)
- After Rig is created by RigManager

---

### State-Based Animations

**Integration with MovementStateManager:**

```lua
-- Connect to state changes
MovementStateManager:ConnectToStateChange(function(previousState, newState, data)
    AnimationController:OnMovementStateChanged(previousState, newState, data)
end)

function AnimationController:OnMovementStateChanged(previousState, newState, data)
    -- Stop previous state animation
    if previousState and self.StateAnimations[previousState] then
        self:StopAnimation(self.StateAnimations[previousState])
    end

    -- Play new state animation
    if newState == MovementStateManager.States.Walking then
        self:PlayDirectionalAnimation("Walking")
    elseif newState == MovementStateManager.States.Sprinting then
        self:PlayDirectionalAnimation("Walking")  -- Same as walking, speed adjusted
    elseif newState == MovementStateManager.States.Crouching then
        self:PlayDirectionalAnimation("CrouchWalking")
    elseif newState == MovementStateManager.States.Sliding then
        self:PlaySlideAnimation(data.Direction)
    end
end
```

---

### Directional Animations

**Purpose:** Different animations for moving forward, left, right, backward

**Animation Naming Convention:**
```lua
AnimationConfig.Animations = {
    WalkingForward = { Id = "rbxassetid://...", ... },
    WalkingLeft = { Id = "rbxassetid://...", ... },
    WalkingRight = { Id = "rbxassetid://...", ... },
    WalkingBackward = { Id = "rbxassetid://...", ... },

    CrouchWalkingForward = { Id = "rbxassetid://...", ... },
    CrouchWalkingLeft = { Id = "rbxassetid://...", ... },
    -- ... etc.
}
```

**Direction Detection:**
```lua
function AnimationController:PlayDirectionalAnimation(baseAnimationName)
    -- Get current movement direction
    local movementDirection = CharacterController.MovementInput

    if movementDirection.Magnitude == 0 then
        -- Not moving - play idle
        self:PlayIdleAnimation()
        return
    end

    -- Determine direction relative to camera
    local direction = self:GetMovementDirection(movementDirection)

    -- Select animation based on direction
    local animationName
    if direction == "Forward" then
        animationName = baseAnimationName .. "Forward"
    elseif direction == "Left" then
        animationName = baseAnimationName .. "Left"
    elseif direction == "Right" then
        animationName = baseAnimationName .. "Right"
    elseif direction == "Backward" then
        animationName = baseAnimationName .. "Backward"
    end

    -- Play animation
    self:PlayAnimation(animationName, 0.2)  -- 0.2s fade-in
end

function AnimationController:GetMovementDirection(movementInput)
    -- Forward/backward takes priority over left/right
    if math.abs(movementInput.Y) > math.abs(movementInput.X) then
        return movementInput.Y > 0 and "Forward" or "Backward"
    else
        return movementInput.X > 0 and "Right" or "Left"
    end
end
```

---

### Animation Speed Adjustment

**Purpose:** Match animation speed to character movement speed

```lua
function AnimationController:UpdateAnimationSpeed()
    local currentTrack = self.Layers.State.Current
    if not currentTrack then return end

    -- Get current velocity
    local velocity = CharacterController.PrimaryPart.AssemblyLinearVelocity
    local horizontalSpeed = Vector2.new(velocity.X, velocity.Z).Magnitude

    -- Get base speed (walk speed)
    local baseSpeed = Config.Gameplay.Character.WalkSpeed  -- 16

    -- Calculate speed multiplier
    local speedMultiplier = horizontalSpeed / baseSpeed

    -- Clamp multiplier (0.5x to 2x)
    speedMultiplier = math.clamp(speedMultiplier, 0.5, 2)

    -- Apply to animation
    currentTrack:AdjustSpeed(speedMultiplier)
end
```

**Example:**
- Walking at 16 studs/s → 1x speed
- Sprinting at 28 studs/s → 1.75x speed
- Crouching at 8 studs/s → 0.5x speed

---

### Idle Animations

**Purpose:** Play idle animation when not moving

```lua
-- Connect to movement activity changes
MovementStateManager:ConnectToMovementChange(function(wasMoving, isMoving)
    if not isMoving and wasMoving then
        -- Stopped moving - play idle
        AnimationController:PlayIdleAnimation()
    end
end)

function AnimationController:PlayIdleAnimation()
    local isCrouching = MovementStateManager:IsInState("Crouching")

    local animationName = isCrouching and "IdleCrouching" or "IdleStanding"

    self:PlayAnimation(animationName, 0.3)  -- 0.3s fade-in
end
```

---

### Airborne Animations

**Purpose:** Play jump/fall animations when not grounded

```lua
-- Connect to grounded state changes
MovementStateManager:ConnectToGroundedChange(function(wasGrounded, isGrounded)
    if not isGrounded and wasGrounded then
        -- Became airborne
        AnimationController:PlayJumpAnimation()
    elseif isGrounded and not wasGrounded then
        -- Landed
        AnimationController:StopAirborneAnimation()
    end
end)

function AnimationController:PlayJumpAnimation()
    -- Play jump animation
    self:PlayAnimation("Jump", 0.1)

    -- After 0.5s, transition to falling
    task.delay(0.5, function()
        if not MovementStateManager.IsGrounded then
            self:PlayAnimation("Falling", 0.2)
        end
    end)
end

function AnimationController:StopAirborneAnimation()
    -- Stop airborne animations
    self:StopAnimation(self.Layers.Airborne.Current)
end
```

---

### Jump Cancel Animations

**Purpose:** Different jump animations for slide jump cancels

```lua
AnimationConfig.Animations = {
    JumpCancel1 = { Id = "rbxassetid://...", ... },
    JumpCancel2 = { Id = "rbxassetid://...", ... },
    JumpCancel3 = { Id = "rbxassetid://...", ... },
}

function AnimationController:PlayJumpCancelAnimation()
    -- Randomly select jump cancel variant
    local variant = math.random(1, 3)
    local animationName = "JumpCancel" .. variant

    self:PlayAnimation(animationName, 0.1)
end
```

---

## ANIMATION CONFIGURATION

**File:** `ReplicatedStorage/Configs/AnimationConfig.lua`

### Animation Definitions

```lua
AnimationConfig.Animations = {
    IdleStanding = {
        Id = "rbxassetid://92194161569395",
        Loop = true,
        Weight = 1.0,
        FadeInTime = 0.2,
        FadeOutTime = 0.2,
        Priority = Enum.AnimationPriority.Core,
        Category = "Idle",
    },
    WalkingForward = {
        Id = "rbxassetid://123456789",
        Loop = true,
        Weight = 1.0,
        FadeInTime = 0.15,
        FadeOutTime = 0.15,
        Priority = Enum.AnimationPriority.Core,
        Category = "Movement",
    },
    -- ... 24+ animations total
}
```

**Animation Properties:**
- `Id` - Roblox asset ID
- `Loop` - Whether animation loops
- `Weight` - Animation weight (0-1) for blending
- `FadeInTime` - Fade-in duration (seconds)
- `FadeOutTime` - Fade-out duration (seconds)
- `Priority` - Animation priority level
- `Category` - Organization category

---

### Animation Enum (Network Replication)

**Purpose:** Compress animation names from ~20 bytes to 1 byte

```lua
AnimationConfig.AnimationEnum = {
    IdleStanding = 1,
    IdleCrouching = 2,
    WalkingForward = 14,
    WalkingLeft = 15,
    WalkingRight = 16,
    WalkingBackward = 17,
    CrouchWalkingForward = 18,
    SlidingForward = 5,
    SlidingLeft = 6,
    SlidingRight = 7,
    Jump = 9,
    JumpCancel1 = 10,
    JumpCancel2 = 11,
    JumpCancel3 = 12,
    Falling = 13,
    WallBoostForward = 22,
    -- ... etc. (24 total)
}

-- Reverse lookup
AnimationConfig.AnimationNames = {}
for name, id in pairs(AnimationConfig.AnimationEnum) do
    AnimationConfig.AnimationNames[id] = name
end
```

**Bandwidth Savings:**
- String "WalkingForward" = 20 bytes
- Uint8 enum = 1 byte
- **95% reduction** in network bandwidth

---

## ANIMATION REPLICATION

### Local Player Animation

**No network replication needed** - plays locally based on input

```lua
-- Client updates own animation
function CharacterController:UpdatePhysics()
    -- Movement updates local animation
    AnimationController:UpdateAnimationSpeed()
end
```

---

### Other Players Animation

**Replicated via CharacterStateReplicated event**

```lua
-- File: StarterPlayerScripts/Systems/Replication/RemoteReplicator.lua

function RemoteReplicator:ApplyStateToCharacter(character, state)
    -- ... position/velocity updates

    -- Apply animation
    if state.AnimationId then
        self:ApplyAnimation(character, state.AnimationId)
    end
end

function RemoteReplicator:ApplyAnimation(character, animationId)
    -- Get animation name from enum
    local animationName = AnimationConfig.AnimationNames[animationId]
    if not animationName then
        return
    end

    -- Check if animation changed
    local lastAnimation = self.LastAnimations[character]
    if lastAnimation == animationName then
        return  -- Same animation, no change
    end

    -- Get animator
    local rig = character:FindFirstChild("Rig")
    if not rig then return end

    local humanoid = rig:FindFirstChild("Humanoid")
    if not humanoid then return end

    local animator = humanoid:FindFirstChild("Animator")
    if not animator then return end

    -- Stop previous animation
    if lastAnimation then
        local prevTrack = self.RemoteAnimationTracks[character][lastAnimation]
        if prevTrack then
            prevTrack:Stop(0.2)
        end
    end

    -- Play new animation
    local track = self:GetOrLoadRemoteAnimation(character, animator, animationName)
    if track then
        track:Play(0.2)
        self.LastAnimations[character] = animationName
    end
end
```

**Animation Track Caching:**
```lua
RemoteReplicator.RemoteAnimationTracks = {}  -- [character][animationName] = track

function RemoteReplicator:GetOrLoadRemoteAnimation(character, animator, animationName)
    if not self.RemoteAnimationTracks[character] then
        self.RemoteAnimationTracks[character] = {}
    end

    -- Check cache
    local track = self.RemoteAnimationTracks[character][animationName]
    if track then
        return track
    end

    -- Load animation
    local animConfig = AnimationConfig.Animations[animationName]
    if not animConfig then
        return nil
    end

    local anim = Instance.new("Animation")
    anim.AnimationId = animConfig.Id

    track = animator:LoadAnimation(anim)
    track.Looped = animConfig.Loop

    -- Cache track
    self.RemoteAnimationTracks[character][animationName] = track

    return track
end
```

---

## RIG MANAGEMENT

**File:** `ServerScriptService/Services/RigManager.lua`

### Purpose

- Creates visual R6 rigs in separate workspace folder
- Manages rig lifecycle (alive vs dead)
- Cleans up dead rigs after fade-out
- Synchronizes rig position to character Root

### Rig Storage

```lua
-- Rigs stored in workspace.Rigs folder (separate from characters)
workspace.Rigs/
    ├── Player1_Rig
    ├── Player2_Rig
    └── Player3_Rig_1  (dead rig)
```

**Why Separate Folder?**
- Keeps workspace clean
- Easy to find all rigs
- Prevents confusion with character models

---

### Rig Creation

```lua
function RigManager:CreateRig(player, character)
    -- Clone rig template from character
    local rigTemplate = character:FindFirstChild("Rig")
    if not rigTemplate then
        LogService:Warn("RIG_MANAGER", "No rig template found")
        return
    end

    -- Clone rig
    local rig = rigTemplate:Clone()
    rig.Name = player.Name .. "_Rig"

    -- Parent to workspace.Rigs folder
    local rigsFolder = workspace:FindFirstChild("Rigs")
    if not rigsFolder then
        rigsFolder = Instance.new("Folder")
        rigsFolder.Name = "Rigs"
        rigsFolder.Parent = workspace
    end

    rig.Parent = rigsFolder

    -- Track rig
    self.ActiveRigs[player] = rig

    -- Start position sync loop
    self:StartRigSync(player, character, rig)

    return rig
end
```

---

### Rig Position Synchronization

**Purpose:** Keep visual rig aligned with physics Root

```lua
function RigManager:StartRigSync(player, character, rig)
    local connection
    connection = RunService.Heartbeat:Connect(function()
        -- Check if character still exists
        if not character.Parent or not character.PrimaryPart then
            connection:Disconnect()
            return
        end

        -- Get Root position
        local rootPosition = character.PrimaryPart.Position
        local rootRotation = character.PrimaryPart.CFrame - character.PrimaryPart.Position

        -- Calculate rig offset (visual rig is slightly above Root)
        local offset = Vector3.new(0, -0.5, 0)

        -- Update rig position
        local rigRootPart = rig:FindFirstChild("HumanoidRootPart")
        if rigRootPart then
            rigRootPart.CFrame = CFrame.new(rootPosition + offset) * rootRotation
        end
    end)

    -- Store connection for cleanup
    self.RigSyncConnections[player] = connection
end
```

---

### Dead Rig Management

**Purpose:** Keep dead rigs around for ragdoll fade-out

```lua
function RigManager:CreateDeadRig(player, character)
    -- Get current rig
    local rig = self.ActiveRigs[player]
    if not rig then return end

    -- Rename to dead rig
    local deadRigIndex = self:GetNextDeadRigIndex(player)
    rig.Name = player.Name .. "_Rig_" .. deadRigIndex

    -- Move to dead rigs tracking
    self.DeadRigs[player] = self.DeadRigs[player] or {}
    table.insert(self.DeadRigs[player], rig)

    -- Clear active rig
    self.ActiveRigs[player] = nil

    -- Stop position sync
    if self.RigSyncConnections[player] then
        self.RigSyncConnections[player]:Disconnect()
        self.RigSyncConnections[player] = nil
    end

    return rig
end
```

---

### Rig Cleanup

```lua
function RigManager:CleanupDeadRig(rig, fadeOutDuration)
    -- Wait for fade-out
    task.wait(fadeOutDuration)

    -- Destroy rig
    rig:Destroy()

    LogService:Debug("RIG_MANAGER", "Cleaned up dead rig", {
        RigName = rig.Name,
    })
end
```

---

## RAGDOLL SYSTEM

**File:** `ReplicatedStorage/Systems/Character/RagdollSystem.lua`

### Purpose

- Converts Motor6Ds to BallSocketConstraints for physics-based ragdoll
- Preserves momentum from death (fall velocity, damage knockback)
- Fades out ragdoll over time
- Cleans up after fade completes

### Motor6D vs BallSocketConstraint

| Motor6D (Alive) | BallSocketConstraint (Ragdoll) |
|-----------------|-------------------------------|
| Fixed rotation | Free rotation within limits |
| Animation control | Physics-based |
| No momentum | Momentum preserved |

---

### Ragdoll Joint Configuration

```lua
RagdollSystem.JOINT_CONFIGS = {
    Neck = {
        UpperAngle = 45,           -- Max angle from upright (degrees)
        TwistLowerAngle = -60,     -- Min twist rotation (degrees)
        TwistUpperAngle = 60,      -- Max twist rotation (degrees)
        MaxFrictionTorque = 10,    -- Resistance to rotation
    },
    ["Left Shoulder"] = {
        UpperAngle = 90,
        TwistLowerAngle = -75,
        TwistUpperAngle = 75,
        MaxFrictionTorque = 5,
    },
    ["Right Shoulder"] = {
        UpperAngle = 90,
        TwistLowerAngle = -75,
        TwistUpperAngle = 75,
        MaxFrictionTorque = 5,
    },
    ["Left Hip"] = {
        UpperAngle = 90,
        TwistLowerAngle = -45,
        TwistUpperAngle = 45,
        MaxFrictionTorque = 8,
    },
    ["Right Hip"] = {
        UpperAngle = 90,
        TwistLowerAngle = -45,
        TwistUpperAngle = 45,
        MaxFrictionTorque = 8,
    },
}
```

---

### Ragdoll Application

```lua
function RagdollSystem:RagdollCharacter(character, options)
    local rig = CharacterLocations:GetRig(character)
    if not rig then
        LogService:Warn("RAGDOLL", "No rig found")
        return
    end

    -- Stop all animations
    local humanoid = rig:FindFirstChild("Humanoid")
    if humanoid then
        local animator = humanoid:FindFirstChild("Animator")
        if animator then
            for _, track in ipairs(animator:GetPlayingAnimationTracks()) do
                track:Stop(0)
            end
        end
    end

    -- Replace Motor6Ds with BallSocketConstraints
    for motorName, config in pairs(self.JOINT_CONFIGS) do
        local motor = self:FindMotor(rig, motorName)
        if motor then
            self:ReplaceWithBallSocket(motor, config)
        end
    end

    -- Preserve momentum
    if options and options.Velocity then
        self:ApplyMomentum(rig, options.Velocity)
    end

    -- Mark as ragdolled
    self.RagdolledCharacters[character] = true

    -- Start fade-out
    if options and options.FadeOut then
        self:FadeOutRagdoll(rig, options.FadeOutDuration or 3)
    end
end
```

---

### Motor Replacement

```lua
function RagdollSystem:ReplaceWithBallSocket(motor, config)
    -- Create BallSocketConstraint
    local constraint = Instance.new("BallSocketConstraint")
    constraint.Name = motor.Name .. "_Ragdoll"

    -- Copy attachments from motor
    constraint.Attachment0 = motor.C0Attachment or self:CreateAttachment(motor.Part0, motor.C0)
    constraint.Attachment1 = motor.C1Attachment or self:CreateAttachment(motor.Part1, motor.C1)

    -- Configure limits
    constraint.LimitsEnabled = true
    constraint.UpperAngle = config.UpperAngle
    constraint.TwistLimitsEnabled = true
    constraint.TwistLowerAngle = config.TwistLowerAngle
    constraint.TwistUpperAngle = config.TwistUpperAngle

    -- Configure friction
    constraint.MaxFrictionTorque = config.MaxFrictionTorque

    -- Parent to part
    constraint.Parent = motor.Part0

    -- Destroy motor
    motor:Destroy()

    return constraint
end
```

---

### Fade-Out Animation

```lua
function RagdollSystem:FadeOutRagdoll(rig, duration)
    local startTime = tick()
    local originalTransparencies = {}

    -- Store original transparencies
    for _, part in ipairs(rig:GetDescendants()) do
        if part:IsA("BasePart") then
            originalTransparencies[part] = part.Transparency
        end
    end

    -- Fade loop
    while (tick() - startTime) < duration do
        local elapsed = tick() - startTime
        local alpha = elapsed / duration

        -- Fade all parts
        for part, originalTransparency in pairs(originalTransparencies) do
            if part.Parent then
                part.Transparency = originalTransparency + ((1 - originalTransparency) * alpha)
            end
        end

        task.wait()
    end

    -- Cleanup
    RigManager:CleanupDeadRig(rig, 0)
end
```

---

## RIG ROTATION & TILTING

**File:** `ReplicatedStorage/Systems/Character/RigRotationUtils.lua`

### Purpose

- Tilts rig to match terrain slope for realistic visuals
- Rotates rig to face movement direction during slides
- Smooth transitions between rotations

### Slope Detection

```lua
function RigRotationUtils:GetSlopeAngle(character)
    local primaryPart = character.PrimaryPart
    if not primaryPart then return 0 end

    -- Raycast down from character
    local rayOrigin = primaryPart.Position
    local rayDirection = Vector3.new(0, -5, 0)

    local result = workspace:Raycast(rayOrigin, rayDirection, raycastParams)

    if result then
        -- Calculate angle from surface normal
        local normalVector = result.Normal
        local angleFromVertical = math.acos(math.min(1, math.max(-1, normalVector.Y)))

        return math.deg(angleFromVertical)
    end

    return 0  -- No ground
end
```

---

### Rig Tilt Application

```lua
function RigRotationUtils:UpdateRigRotation(character, cameraAngleY)
    local rig = CharacterLocations:GetRig(character)
    if not rig then return end

    local slopeAngle = self:GetSlopeAngle(character)

    -- Clamp tilt angle
    local maxTilt = Config.Gameplay.Character.RigRotation.MaxTiltAngle  -- 30°
    local tiltAngle = math.min(maxTilt, slopeAngle)

    -- Calculate target rotation
    local targetRotation = CFrame.Angles(
        math.rad(tiltAngle),  -- Pitch (slope)
        cameraAngleY,         -- Yaw (camera direction)
        0                     -- Roll (no rolling)
    )

    -- Smooth transition
    local rigRoot = rig.PrimaryPart
    local currentRotation = rigRoot.CFrame - rigRoot.Position

    local smoothness = Config.Gameplay.Character.RigRotation.Smoothness  -- 10
    local alpha = smoothness * deltaTime

    local smoothedRotation = currentRotation:Lerp(targetRotation, alpha)

    -- Apply rotation
    rigRoot.CFrame = CFrame.new(rigRoot.Position) * smoothedRotation
end
```

