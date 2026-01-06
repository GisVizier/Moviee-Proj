# MOVEMENT SYSTEMS DOCUMENTATION

> **Purpose:** Complete documentation of movement state management, physics, sliding, and wall jump systems.

---

## TABLE OF CONTENTS

1. [System Overview](#system-overview)
2. [Movement State Manager](#movement-state-manager)
3. [Physics Implementation](#physics-implementation)
4. [Ground Detection](#ground-detection)
5. [Sliding System](#sliding-system)
6. [Wall Jump System](#wall-jump-system)
7. [Integration Patterns](#integration-patterns)

---

## SYSTEM OVERVIEW

### Movement Architecture

The movement system is built on a **modern constraint-based physics system** with **priority-based state management**:

```
┌───────────────────────────────────────────────────────┐
│ INPUT LAYER                                           │
│  InputManager → detects hardware input (WASD, touch)  │
└────────────────────┬──────────────────────────────────┘
                     ↓
┌───────────────────────────────────────────────────────┐
│ STATE LAYER                                           │
│  MovementStateManager → Walking/Crouching/Sliding     │
└────────────────────┬──────────────────────────────────┘
                     ↓
┌───────────────────────────────────────────────────────┐
│ PHYSICS LAYER                                         │
│  VectorForce + AlignOrientation → apply forces       │
└───────────────────────────────────────────────────────┘
```

### Movement States

| State | Priority | Speed | Transition From | Transition To |
|-------|----------|-------|-----------------|---------------|
| **Walking** | 1 (lowest) | 16 studs/s | Any | Sprinting, Crouching, Sliding |
| **Sprinting** | 2 | 28 studs/s | Walking | Walking, Sliding |
| **Crouching** | 3 | 8 studs/s | Walking, Sprinting | Walking, Sliding |
| **Sliding** | 4 (highest) | 45 studs/s | Sprinting, Crouching | Walking, Crouching |

**Priority Rules:**
- Can always transition to **higher** priority state
- Can transition to **lower** priority when conditions met
- Sliding → any state allowed (slide end)

---

## MOVEMENT STATE MANAGER

**File:** `ReplicatedStorage/Systems/Movement/MovementStateManager.lua`

### Purpose
Manages movement state transitions with priority-based rules and callback system.

### State Enum

```lua
MovementStateManager.States = {
    Walking = 1,
    Sprinting = 2,
    Crouching = 3,
    Sliding = 4,
}
```

### State Variables

```lua
MovementStateManager.CurrentState = States.Walking
MovementStateManager.IsMoving = false       -- Movement activity
MovementStateManager.IsGrounded = true      -- Ground contact
MovementStateManager.VisualCrouched = false -- Visual crouch state
```

### Core Functions

#### `MovementStateManager:TransitionTo(newState, data)`

**Purpose:** Attempts to transition to a new movement state

**Parameters:**
- `newState` (number) - Target state from States enum
- `data` (table) - Optional data passed to callbacks

**Returns:** `boolean` - True if transition successful

**Code Pattern:**
```lua
function MovementStateManager:TransitionTo(newState, data)
    -- Check if transition is allowed
    if not self:CanTransitionTo(newState) then
        return false
    end

    local previousState = self.CurrentState
    self.CurrentState = newState

    -- Fire state change callbacks
    for _, callback in ipairs(self.StateChangeCallbacks) do
        callback(previousState, newState, data)
    end

    -- Update visual crouch state
    self:UpdateVisualCrouchForState(newState)

    return true
end
```

**Usage:**
```lua
-- Transition to sprinting
MovementStateManager:TransitionTo(MovementStateManager.States.Sprinting)

-- Transition to sliding with direction data
MovementStateManager:TransitionTo(MovementStateManager.States.Sliding, {
    Direction = Vector3.new(0, 0, -1),
    InitialVelocity = 45,
})
```

---

#### `MovementStateManager:CanTransitionTo(newState)`

**Purpose:** Checks if transition to new state is allowed

**Transition Rules:**
```lua
function MovementStateManager:CanTransitionTo(newState)
    local currentState = self.CurrentState

    -- Always allow transition to same state
    if currentState == newState then
        return true
    end

    -- Priority system
    local currentPriority = currentState
    local newPriority = newState

    -- Higher priority states can always be entered
    if newPriority > currentPriority then
        return true
    end

    -- Sliding can transition to any lower state (slide end)
    if currentState == States.Sliding then
        return true
    end

    -- Crouching can transition to walking/sprinting (uncrouch)
    if currentState == States.Crouching and (newState == States.Walking or newState == States.Sprinting) then
        return true
    end

    -- Sprinting can transition to walking (stop sprinting)
    if currentState == States.Sprinting and newState == States.Walking then
        return true
    end

    return false
end
```

---

#### `MovementStateManager:UpdateMoving(isMoving)`

**Purpose:** Updates movement activity and fires callbacks

```lua
function MovementStateManager:UpdateMoving(isMoving)
    if self.IsMoving ~= isMoving then
        local wasMoving = self.IsMoving
        self.IsMoving = isMoving

        -- Fire movement change callbacks
        for _, callback in ipairs(self.MovementChangeCallbacks) do
            callback(wasMoving, isMoving)
        end
    end
end
```

**Usage:**
```lua
-- Player started moving
MovementStateManager:UpdateMoving(true)

-- Player stopped moving
MovementStateManager:UpdateMoving(false)
```

---

#### `MovementStateManager:UpdateGrounded(isGrounded)`

**Purpose:** Updates ground contact state and fires callbacks

```lua
function MovementStateManager:UpdateGrounded(isGrounded)
    if self.IsGrounded ~= isGrounded then
        local wasGrounded = self.IsGrounded
        self.IsGrounded = isGrounded

        -- Fire grounded change callbacks
        for _, callback in ipairs(self.GroundedChangeCallbacks) do
            callback(wasGrounded, isGrounded)
        end
    end
end
```

**Triggers:**
- Landing from jump
- Becoming airborne
- Slide buffering system

---

### Callback System

#### `MovementStateManager:ConnectToStateChange(callback)`

**Purpose:** Register callback for state transitions

**Callback Signature:**
```lua
function(previousState, newState, data)
    -- previousState: number (States enum)
    -- newState: number (States enum)
    -- data: table (optional transition data)
end
```

**Usage:**
```lua
MovementStateManager:ConnectToStateChange(function(previousState, newState, data)
    if newState == MovementStateManager.States.Sliding then
        print("Started sliding with direction:", data.Direction)
    elseif previousState == MovementStateManager.States.Sliding then
        print("Ended sliding")
    end
end)
```

---

#### `MovementStateManager:ConnectToMovementChange(callback)`

**Purpose:** Register callback for movement activity changes

**Callback Signature:**
```lua
function(wasMoving, isMoving)
    -- wasMoving: boolean (previous movement state)
    -- isMoving: boolean (current movement state)
end
```

**Usage:**
```lua
MovementStateManager:ConnectToMovementChange(function(wasMoving, isMoving)
    if isMoving and not wasMoving then
        print("Player started moving")
    elseif not isMoving and wasMoving then
        print("Player stopped moving")
    end
end)
```

---

#### `MovementStateManager:ConnectToGroundedChange(callback)`

**Purpose:** Register callback for ground contact changes

**Callback Signature:**
```lua
function(wasGrounded, isGrounded)
    -- wasGrounded: boolean (previous grounded state)
    -- isGrounded: boolean (current grounded state)
end
```

**Usage:**
```lua
MovementStateManager:ConnectToGroundedChange(function(wasGrounded, isGrounded)
    if isGrounded and not wasGrounded then
        print("Player landed")
    elseif not isGrounded and wasGrounded then
        print("Player became airborne")
    end
end)
```

---

## PHYSICS IMPLEMENTATION

**File:** `ReplicatedStorage/Systems/Movement/MovementUtils.lua`

### Modern Constraint System

This project uses **VectorForce** and **AlignOrientation** instead of legacy BodyVelocity:

**Benefits:**
- More responsive and predictable
- Better integration with modern Roblox physics
- Supports network ownership for client-side simulation

### VectorForce (Horizontal Movement)

#### Configuration
```lua
Config.Gameplay.Character.MovementForce = 370  -- studs/s² acceleration
Config.Gameplay.Character.FrictionMultiplier = 0.78  -- Ground friction
Config.Gameplay.Character.AirControlMultiplier = 0.25  -- Air steering
```

#### Setup
```lua
function MovementUtils:SetupPhysicsConstraints(primaryPart)
    local movementAttachment = Instance.new("Attachment")
    movementAttachment.Name = "MovementAttachment"
    movementAttachment.Parent = primaryPart

    local vectorForce = Instance.new("VectorForce")
    vectorForce.Name = "MovementForce"
    vectorForce.Attachment0 = movementAttachment
    vectorForce.Force = Vector3.new(0, 0, 0)
    vectorForce.RelativeTo = Enum.ActuatorRelativeTo.World  -- World-space forces
    vectorForce.ApplyAtCenterOfMass = true
    vectorForce.Parent = primaryPart

    return vectorForce
end
```

#### Movement Application
```lua
function MovementUtils:ApplyMovementForce(vectorForce, movementDirection, speed, isGrounded)
    local forceMultiplier = Config.Gameplay.Character.MovementForce

    -- Reduce air control (prevent air strafing)
    if not isGrounded then
        forceMultiplier = forceMultiplier * Config.Gameplay.Character.AirControlMultiplier
    end

    -- Calculate force (direction × speed × acceleration)
    local force = movementDirection * speed * forceMultiplier

    -- Apply horizontal force only (no vertical)
    vectorForce.Force = Vector3.new(force.X, 0, force.Z)
end
```

**Usage:**
```lua
-- Every frame in CharacterController
local movementDirection = self:CalculateMovementDirection()  -- Camera-relative
local speed = self:GetCurrentSpeed()  -- Based on movement state
local isGrounded = MovementStateManager.IsGrounded

MovementUtils:ApplyMovementForce(
    self.VectorForce,
    movementDirection,
    speed,
    isGrounded
)
```

---

### AlignOrientation (Character Rotation)

#### Configuration
```lua
Config.Gameplay.Character.MaxRotationTorque = 40000  -- High torque for snappy rotation
Config.Gameplay.Character.RotationResponsiveness = 15  -- Smoothness
```

#### Setup
```lua
function MovementUtils:SetupPhysicsConstraints(primaryPart)
    local rotationAttachment = Instance.new("Attachment")
    rotationAttachment.Name = "RotationAttachment"
    rotationAttachment.Parent = primaryPart

    local alignOrientation = Instance.new("AlignOrientation")
    alignOrientation.Name = "CharacterRotation"
    alignOrientation.Attachment0 = rotationAttachment
    alignOrientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
    alignOrientation.CFrame = CFrame.new()
    alignOrientation.MaxTorque = Config.Gameplay.Character.MaxRotationTorque
    alignOrientation.Responsiveness = Config.Gameplay.Character.RotationResponsiveness
    alignOrientation.RigidityEnabled = false  -- Allow smooth interpolation
    alignOrientation.Parent = primaryPart

    return alignOrientation
end
```

#### Rotation Application
```lua
function MovementUtils:ApplyRotation(alignOrientation, cameraYAngle)
    -- Rotate character to face camera direction (Y-axis only)
    alignOrientation.CFrame = CFrame.Angles(0, cameraYAngle, 0)
end
```

**Usage:**
```lua
-- Every frame in CharacterController
local cameraYAngle = CameraController.AngleY

MovementUtils:ApplyRotation(self.AlignOrientation, cameraYAngle)
```

---

### Velocity Reading

**Never set velocity directly** - use VectorForce instead. Read velocity for:
- Animation state (walk vs idle)
- Slide direction detection
- Airborne velocity bonuses

```lua
-- ✅ CORRECT - Read velocity
local currentVelocity = primaryPart.AssemblyLinearVelocity
local horizontalSpeed = Vector2.new(currentVelocity.X, currentVelocity.Z).Magnitude

if horizontalSpeed > 0.5 then
    MovementStateManager:UpdateMoving(true)
else
    MovementStateManager:UpdateMoving(false)
end

-- ❌ WRONG - Set velocity directly
primaryPart.Velocity = newVelocity  -- Breaks physics!
```

---

## GROUND DETECTION

**File:** `ReplicatedStorage/Systems/Movement/MovementUtils.lua`

### 5-Point Raycast System

**Purpose:** Robust ground detection using multiple raycasts from Feet part

#### Configuration
```lua
Config.Gameplay.Character.GroundRayOffset = 0.25   -- Distance above Feet bottom
Config.Gameplay.Character.GroundRayDistance = 0.6  -- How far down to check
```

#### Raycast Pattern
```
       Feet Part (top-down view)

        +Z
        |
    +---+---+  (Forward)
    |   |   |
-X--+---C---+--+X  (Center + 4 corners)
    |   |   |
    +---+---+  (Backward)
        |
        -Z
```

#### Implementation
```lua
function MovementUtils:CheckGrounded(character, primaryPart, raycastParams)
    local feetPart = CharacterLocations:GetFeet(character)
    local feetPosition = feetPart.Position
    local feetSize = feetPart.Size

    -- Calculate base ray origin (bottom of Feet + offset)
    local bottomOfFeet = feetPosition - Vector3.new(0, feetSize.Y / 2, 0)
    local baseRayOrigin = bottomOfFeet + Vector3.new(0, GROUND_RAY_OFFSET, 0)

    -- Define 5 ray origins (center + 4 corners)
    local offsetX = feetSize.X / 4
    local offsetZ = feetSize.Z / 4

    local rayOrigins = {
        baseRayOrigin,                                    -- Center
        baseRayOrigin + Vector3.new(offsetX, 0, 0),      -- Right
        baseRayOrigin - Vector3.new(offsetX, 0, 0),      -- Left
        baseRayOrigin + Vector3.new(0, 0, offsetZ),      -- Forward
        baseRayOrigin - Vector3.new(0, 0, offsetZ),      -- Backward
    }

    -- Cast all rays (if ANY hit ground, player is grounded)
    for _, origin in ipairs(rayOrigins) do
        local rayDirection = Vector3.new(0, -GROUND_RAY_DISTANCE, 0)
        local result = workspace:Raycast(origin, rayDirection, raycastParams)

        if result then
            return true, result  -- Hit ground
        end
    end

    return false, nil  -- Not grounded
end
```

**Why 5 points?**
- Center ray: Detects ground under character
- Corner rays: Detect slopes and edges
- Prevents "floating" on edges

---

### Raycast Caching

**Optimization:** Cache results for 100ms to reduce computation

```lua
function MovementUtils:CheckGroundedCached(character, primaryPart, raycastParams)
    local cacheKey = tostring(character)
    local currentTime = tick()

    -- Check cache
    local cached = self.GroundCheckCache[cacheKey]
    if cached and (currentTime - cached.timestamp) < 0.1 then
        return cached.isGrounded, cached.result
    end

    -- Perform raycast
    local isGrounded, result = self:CheckGrounded(character, primaryPart, raycastParams)

    -- Cache result
    self.GroundCheckCache[cacheKey] = {
        isGrounded = isGrounded,
        result = result,
        timestamp = currentTime,
    }

    return isGrounded, result
end
```

---

### Slope Detection

```lua
function MovementUtils:GetSlopeAngle(raycastResult)
    if not raycastResult then
        return 0
    end

    local normalVector = raycastResult.Normal
    local angle = math.acos(math.min(1, math.max(-1, normalVector.Y)))
    return math.deg(angle)  -- Convert to degrees
end

function MovementUtils:IsWalkableSlope(raycastResult)
    local slopeAngle = self:GetSlopeAngle(raycastResult)
    local maxWalkableAngle = Config.Gameplay.Character.MaxWalkableSlopeAngle  -- 48°

    return slopeAngle <= maxWalkableAngle
end
```

---

## SLIDING SYSTEM

**Files:**
- `ReplicatedStorage/Systems/Movement/SlidingSystem.lua`
- `ReplicatedStorage/Systems/Movement/SlidingPhysics.lua`
- `ReplicatedStorage/Systems/Movement/SlidingBuffer.lua`
- `ReplicatedStorage/Systems/Movement/SlidingState.lua`

### Configuration

```lua
Config.Gameplay.Sliding = {
    InitialVelocity = 45,           -- Starting slide speed (studs/s)
    Deceleration = 15,              -- How fast slide loses speed
    MinVelocity = 8,                -- Minimum speed before slide ends

    CoyoteTime = 0.1,               -- Landing grace period
    Cooldown = 0.55,                -- Delay between slides

    SlideDuration = 0.6,            -- Max slide duration
    JumpCancelCoyoteTime = 0.15,    -- Jump cancel window after slide

    AirborneVelocityBonus = {
        Enabled = true,
        MinFallDistance = 5,        -- Minimum fall for bonus
        VelocityPerStud = 0.5,      -- Bonus per stud fallen
        MaxBonus = 20,              -- Maximum bonus velocity
    },
}
```

---

### Slide Activation

#### Function: `SlidingSystem:CanStartSlide(movementInput, isCrouching, isGrounded)`

**Conditions:**
1. Must have movement input (not idle)
2. Must be grounded OR have buffered slide
3. Not on cooldown

```lua
function SlidingSystem:CanStartSlide(movementInput, isCrouching, isGrounded)
    -- Must be moving
    if not movementInput or movementInput.Magnitude == 0 then
        return false
    end

    -- Must be grounded or buffered
    if not isGrounded and not self:IsSlideBuffered() then
        return false
    end

    -- Check cooldown
    if self:IsCrouchCooldownActive() then
        return false
    end

    return true
end
```

**Usage:**
```lua
-- In CharacterController
if InputManager.IsCrouching then
    local movementInput = self:GetMovementInput()
    local isGrounded = MovementStateManager.IsGrounded

    if SlidingSystem:CanStartSlide(movementInput, true, isGrounded) then
        -- Start slide
        local slideDirection = self:CalculateSlideDirection()
        SlidingSystem:StartSlide(slideDirection)
    end
end
```

---

### Slide Buffering

**Purpose:** Allow slide input during jump for execution on landing

#### Function: `SlidingSystem:BufferSlide(direction)`

```lua
function SlidingSystem:BufferSlide(direction)
    if not self:CanBufferSlide() then
        return false
    end

    self.IsSlideBuffered = true
    self.BufferedSlideDirection = direction

    LogService:Debug("SLIDING", "Slide buffered", {
        Direction = direction,
    })

    return true
end
```

**Buffer Execution:**
```lua
-- When landing is detected
MovementStateManager:ConnectToGroundedChange(function(wasGrounded, isGrounded)
    if isGrounded and not wasGrounded then
        -- Just landed
        if SlidingSystem:IsSlideBuffered() then
            local bufferedDirection = SlidingSystem:GetBufferedSlideDirection()
            SlidingSystem:StartSlide(bufferedDirection)
            SlidingSystem:ClearSlideBuffer()
        end
    end
end)
```

---

### Slide Physics

#### Function: `SlidingSystem:StartSlide(direction)`

```lua
function SlidingSystem:StartSlide(direction)
    -- Transition to sliding state
    MovementStateManager:TransitionTo(MovementStateManager.States.Sliding, {
        Direction = direction,
        InitialVelocity = Config.Gameplay.Sliding.InitialVelocity,
    })

    -- Set slide state
    self.IsSliding = true
    self.SlideDirection = direction
    self.SlideVelocity = Config.Gameplay.Sliding.InitialVelocity
    self.SlideStartTime = tick()

    -- Apply airborne velocity bonus (if landed from height)
    if self.AirbornePeakY > 0 then
        local fallDistance = self.AirbornePeakY - self.Character.PrimaryPart.Position.Y
        local bonus = self:CalculateAirborneBonus(fallDistance)
        self.SlideVelocity = self.SlideVelocity + bonus
    end

    -- Reset airborne tracking
    self.AirbornePeakY = 0

    -- Start slide update loop
    self:StartSlideLoop()
end
```

---

#### Slide Update Loop

```lua
function SlidingSystem:UpdateSlide(deltaTime)
    if not self.IsSliding then
        return
    end

    -- Apply deceleration
    local deceleration = Config.Gameplay.Sliding.Deceleration
    self.SlideVelocity = math.max(
        Config.Gameplay.Sliding.MinVelocity,
        self.SlideVelocity - (deceleration * deltaTime)
    )

    -- Check if slide should end
    local slideDuration = tick() - self.SlideStartTime
    if slideDuration >= Config.Gameplay.Sliding.SlideDuration or
       self.SlideVelocity <= Config.Gameplay.Sliding.MinVelocity then
        self:EndSlide()
        return
    end

    -- Apply slide force
    local slideForce = self.SlideDirection * self.SlideVelocity * MovementForce
    self.VectorForce.Force = Vector3.new(slideForce.X, 0, slideForce.Z)
end
```

---

### Jump Cancel System

**Purpose:** Allow mid-air direction change after slide jump

#### Function: `SlidingSystem:CanJumpCancel()`

```lua
function SlidingSystem:CanJumpCancel()
    if not self.LastSlideStopTime then
        return false
    end

    local timeSinceSlideStop = tick() - self.LastSlideStopTime
    return timeSinceSlideStop <= Config.Gameplay.Sliding.JumpCancelCoyoteTime
end
```

**Usage:**
```lua
-- In CharacterController
if InputManager.IsJumping and SlidingSystem:CanJumpCancel() then
    -- Allow direction change mid-air
    SlidingSystem.JumpCancelPerformed = true
    local newDirection = self:CalculateMovementDirection()
    -- Apply new direction
end
```

---

### Airborne Velocity Bonus

**Purpose:** Reward player for landing from height with extra slide speed

```lua
function SlidingSystem:CalculateAirborneBonus(fallDistance)
    local config = Config.Gameplay.Sliding.AirborneVelocityBonus

    if not config.Enabled then
        return 0
    end

    if fallDistance < config.MinFallDistance then
        return 0
    end

    local bonus = fallDistance * config.VelocityPerStud
    return math.min(bonus, config.MaxBonus)
end

-- Track peak Y while airborne
MovementStateManager:ConnectToGroundedChange(function(wasGrounded, isGrounded)
    if not isGrounded and wasGrounded then
        -- Became airborne - track peak Y
        SlidingSystem.AirbornePeakY = character.PrimaryPart.Position.Y
    elseif isGrounded and not wasGrounded then
        -- Landed - calculate bonus (used in StartSlide)
        -- (bonus applied automatically in StartSlide)
    end
end)
```

---

## WALL JUMP SYSTEM

**File:** `ReplicatedStorage/Systems/Movement/WallJumpUtils.lua`

### Configuration

```lua
Config.Gameplay.Character.WallJump = {
    Enabled = true,
    VerticalBoost = 48,           -- Upward velocity added
    HorizontalBoost = 18,         -- Outward/forward velocity
    WallPushForce = 28,           -- Push force away from wall
    WallDetectionDistance = 3.5,  -- Raycast range (studs)
    MinWallAngle = 55,            -- Minimum angle relative to vertical
    RequireAirborne = true,       -- Must be off ground
    RequireSprinting = true,      -- Must be sprinting
    MaxCharges = 2,               -- Consecutive wall jumps allowed
    CooldownBetweenJumps = 0.2,   -- Delay between wall jumps
}
```

---

### Wall Detection

#### Function: `WallJumpUtils:DetectWall(character, movementDirection)`

**Purpose:** Raycasts in 4 directions to find nearby walls

```lua
function WallJumpUtils:DetectWall(character, movementDirection)
    local primaryPart = character.PrimaryPart
    local position = primaryPart.Position

    local raycastDistance = Config.Gameplay.Character.WallJump.WallDetectionDistance

    -- Define 4 raycast directions (forward, left, right, backward)
    local directions = {
        movementDirection,                           -- Forward
        movementDirection:Cross(Vector3.new(0, 1, 0)),  -- Left
        -movementDirection:Cross(Vector3.new(0, 1, 0)), -- Right
        -movementDirection,                          -- Backward
    }

    -- Cast rays in each direction
    for _, direction in ipairs(directions) do
        local rayOrigin = position
        local rayDirection = direction * raycastDistance

        local result = workspace:Raycast(rayOrigin, rayDirection, raycastParams)

        if result then
            -- Check if surface is wall-like (angle check)
            if self:IsWall(result.Normal) then
                return result, direction
            end
        end
    end

    return nil, nil  -- No wall found
end
```

---

### Wall Angle Validation

```lua
function WallJumpUtils:IsWall(surfaceNormal)
    -- Calculate angle from vertical (Y-axis)
    local verticalDot = surfaceNormal:Dot(Vector3.new(0, 1, 0))
    local angleFromVertical = math.deg(math.acos(math.min(1, math.max(-1, verticalDot))))

    local minWallAngle = Config.Gameplay.Character.WallJump.MinWallAngle

    -- Wall must be steep enough (> 55° from vertical)
    return angleFromVertical >= minWallAngle
end
```

---

### Wall Jump Execution

#### Function: `WallJumpUtils:PerformWallJump(character, wallNormal, wallDirection)`

```lua
function WallJumpUtils:PerformWallJump(character, wallNormal, wallDirection)
    local primaryPart = character.PrimaryPart

    -- Calculate jump direction (away from wall + upward)
    local pushDirection = wallNormal  -- Away from wall
    local verticalBoost = Vector3.new(0, Config.Gameplay.Character.WallJump.VerticalBoost, 0)
    local horizontalBoost = pushDirection * Config.Gameplay.Character.WallJump.HorizontalBoost

    -- Apply velocity
    local newVelocity = primaryPart.AssemblyLinearVelocity + verticalBoost + horizontalBoost
    primaryPart.AssemblyLinearVelocity = newVelocity

    -- Increment wall jump charge count
    self.WallJumpCharges = (self.WallJumpCharges or 0) + 1

    -- Set cooldown
    self.LastWallJumpTime = tick()

    -- Fire animation event
    RemoteEvents:FireServer("PlayAnimation", {
        AnimationName = "WallBoostForward",
    })

    LogService:Debug("WALL_JUMP", "Wall jump performed", {
        Direction = pushDirection,
        Charges = self.WallJumpCharges,
    })
end
```

---

### Charge System

**Purpose:** Limit consecutive wall jumps to prevent infinite wall climbing

```lua
function WallJumpUtils:CanWallJump(character, isGrounded, isSprinting)
    local config = Config.Gameplay.Character.WallJump

    if not config.Enabled then
        return false
    end

    -- Must be airborne
    if isGrounded and config.RequireAirborne then
        return false
    end

    -- Must be sprinting
    if not isSprinting and config.RequireSprinting then
        return false
    end

    -- Check charges
    if (self.WallJumpCharges or 0) >= config.MaxCharges then
        return false
    end

    -- Check cooldown
    if self.LastWallJumpTime then
        local timeSinceLastJump = tick() - self.LastWallJumpTime
        if timeSinceLastJump < config.CooldownBetweenJumps then
            return false
        end
    end

    return true
end

-- Reset charges on landing
MovementStateManager:ConnectToGroundedChange(function(wasGrounded, isGrounded)
    if isGrounded and not wasGrounded then
        WallJumpUtils.WallJumpCharges = 0
    end
end)
```

---

## INTEGRATION PATTERNS

### Movement State + Physics Integration

```lua
-- File: StarterPlayerScripts/Controllers/CharacterController.lua

function CharacterController:UpdatePhysics()
    -- 1. Get current movement state
    local currentState = MovementStateManager.CurrentState

    -- 2. Calculate speed based on state
    local speed = self:GetSpeedForState(currentState)

    -- 3. Get movement direction (camera-relative)
    local movementDirection = self:CalculateMovementDirection()

    -- 4. Check if sliding (different physics)
    if currentState == MovementStateManager.States.Sliding then
        -- Sliding system handles physics
        return
    end

    -- 5. Apply movement force
    local isGrounded = MovementStateManager.IsGrounded
    MovementUtils:ApplyMovementForce(
        self.VectorForce,
        movementDirection,
        speed,
        isGrounded
    )

    -- 6. Apply rotation
    local cameraYAngle = CameraController.AngleY
    MovementUtils:ApplyRotation(self.AlignOrientation, cameraYAngle)
end

function CharacterController:GetSpeedForState(state)
    if state == MovementStateManager.States.Sprinting then
        return Config.Gameplay.Character.SprintSpeed  -- 28
    elseif state == MovementStateManager.States.Crouching then
        return Config.Gameplay.Character.CrouchSpeed  -- 8
    elseif state == MovementStateManager.States.Sliding then
        return SlidingSystem.SlideVelocity  -- Dynamic
    else
        return Config.Gameplay.Character.WalkSpeed  -- 16
    end
end
```

---

### Callback Integration Example

```lua
-- File: StarterPlayerScripts/Controllers/AnimationController.lua

-- Connect to state changes for animation
MovementStateManager:ConnectToStateChange(function(previousState, newState, data)
    if newState == MovementStateManager.States.Walking then
        AnimationController:PlayWalkAnimation()
    elseif newState == MovementStateManager.States.Sprinting then
        AnimationController:PlaySprintAnimation()
    elseif newState == MovementStateManager.States.Crouching then
        AnimationController:PlayCrouchAnimation()
    elseif newState == MovementStateManager.States.Sliding then
        AnimationController:PlaySlideAnimation(data.Direction)
    end
end)

-- Connect to movement activity for idle animations
MovementStateManager:ConnectToMovementChange(function(wasMoving, isMoving)
    if not isMoving and wasMoving then
        -- Player stopped moving - play idle animation
        local isCrouching = MovementStateManager:IsInState("Crouching")
        AnimationController:PlayIdleAnimation(isCrouching)
    end
end)

-- Connect to grounded changes for airborne animations
MovementStateManager:ConnectToGroundedChange(function(wasGrounded, isGrounded)
    if not isGrounded and wasGrounded then
        -- Just became airborne
        AnimationController:PlayJumpAnimation()
    elseif isGrounded and not wasGrounded then
        -- Just landed
        AnimationController:StopAirborneAnimation()
    end
end)
```

