# INPUT & CAMERA SYSTEMS DOCUMENTATION

> **Purpose:** Complete documentation of multi-platform input handling, camera control, and mobile support systems.

---

## TABLE OF CONTENTS

1. [Input System Overview](#input-system-overview)
2. [InputManager Architecture](#inputmanager-architecture)
3. [Mobile Controls](#mobile-controls)
4. [Camera System](#camera-system)
5. [Keybind Customization](#keybind-customization)
6. [Controller Support](#controller-support)
7. [Integration Patterns](#integration-patterns)

---

## INPUT SYSTEM OVERVIEW

### Supported Platforms

| Platform | Input Methods | Auto-Detection |
|----------|--------------|----------------|
| **PC** | Keyboard + Mouse | ✅ Default |
| **Mobile** | Touch + Virtual Controls | ✅ Auto-enables on touch devices |
| **Console** | Controller (Gamepad) | ✅ Detects on connection |

### Input Flow

```
Hardware Input
    ↓
InputManager (detection + normalization)
    ↓
Callback System (Movement, Jump, Look, etc.)
    ↓
CharacterController / CameraController
    ↓
Physics / Camera Updates
```

---

## INPUTMANAGER ARCHITECTURE

**File:** `StarterPlayerScripts/Controllers/InputManager.lua` (420+ lines)

### Core Responsibilities

1. **Platform Detection** - Automatically detects input mode
2. **Input Normalization** - Converts all inputs to unified format
3. **Callback System** - Fires callbacks for game systems
4. **State Tracking** - Maintains current input state
5. **Conflict Resolution** - Last-key-wins for movement

### Input Modes

```lua
InputManager.InputMode = "Keyboard" | "Mobile" | "Controller"
```

**Mode Detection:**
```lua
function InputManager:DetectInputMode()
    -- Check for gamepad first
    if UserInputService:GetGamepadConnected(Enum.UserInputType.Gamepad1) then
        self.InputMode = "Controller"
        return
    end

    -- Check for touch-only devices
    if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
        self.InputMode = "Mobile"
        return
    end

    -- Default to keyboard
    self.InputMode = "Keyboard"
end
```

**Auto-Switching:**
- Detects gamepad connection/disconnection
- Switches modes automatically
- Updates UI elements (hides mobile controls on keyboard input)

---

### Input State Tracking

```lua
-- Movement state
InputManager.Movement = Vector2.new(0, 0)  -- X = horizontal, Y = vertical

-- Look delta (mouse/controller/touch)
InputManager.LookDelta = Vector2.new(0, 0)

-- Button states
InputManager.IsJumping = false
InputManager.IsSprinting = false
InputManager.IsCrouching = false

-- Multi-source crouch tracking
InputManager.SlideInputStates = {
    LeftShift = false,      -- PC sprint/slide key
    RightClick = false,     -- PC alternative slide
    ControllerCrouch = false,  -- Controller L2 button
    MobileCrouch = false,   -- Mobile virtual button
    ScrollWheel = false,    -- Scroll wheel slide
}
```

**Why Multi-Source Crouch?**
- Allows multiple inputs to trigger slide (LeftShift OR ScrollWheel OR RightClick)
- Prevents slide cancellation when one input releases but another is still active
- Enables flexible control schemes

---

### Last-Key-Wins Priority System

**Problem:** Pressing W+S simultaneously causes stuck state

**Solution:** Track which key was pressed most recently

```lua
InputManager.HorizontalPriority = nil  -- "A" or "D" or nil
InputManager.VerticalPriority = nil    -- "W" or "S" or nil
```

**Implementation:**
```lua
-- When W is pressed
if inputObject.KeyCode == Enum.KeyCode.W then
    self.VerticalPriority = "W"
    self.Movement = Vector2.new(self.Movement.X, 1)
end

-- When S is pressed (overrides W if pressed after)
if inputObject.KeyCode == Enum.KeyCode.S then
    self.VerticalPriority = "S"
    self.Movement = Vector2.new(self.Movement.X, -1)
end

-- When W is released
if inputObject.KeyCode == Enum.KeyCode.W then
    if self.VerticalPriority == "W" then
        -- Only clear if W was the last key pressed
        self.VerticalPriority = nil
        self.Movement = Vector2.new(self.Movement.X, 0)
    end
    -- If S is still held, movement stays at -1
end
```

**Benefits:**
- Instant direction switching
- No stuck movement states
- Smooth diagonal movement

---

### Callback System

#### Available Callbacks

| Callback Type | Fired When | Signature |
|--------------|------------|-----------|
| **Movement** | Movement input changes | `function(direction: Vector2)` |
| **Jump** | Jump button pressed/released | `function(isJumping: boolean)` |
| **Look** | Mouse/controller look input | `function(delta: Vector2)` |
| **Sprint** | Sprint button state changes | `function(isSprinting: boolean)` |
| **Crouch** | Crouch/slide button state changes | `function(isCrouching: boolean)` |
| **ToggleCameraMode** | Camera mode toggle (unused) | `function()` |

#### Registration

```lua
function InputManager:ConnectCallback(callbackType, callback)
    if not self.Callbacks[callbackType] then
        LogService:Warn("INPUT", "Invalid callback type", { Type = callbackType })
        return
    end

    table.insert(self.Callbacks[callbackType], callback)
end
```

#### Usage Example

```lua
-- File: CharacterController.lua

local InputManager = require(Locations.Controllers.InputManager)

-- Connect to movement input
InputManager:ConnectCallback("Movement", function(direction)
    CharacterController.MovementInput = direction
end)

-- Connect to jump input
InputManager:ConnectCallback("Jump", function(isJumping)
    if isJumping and MovementStateManager.IsGrounded then
        CharacterController:Jump()
    end
end)

-- Connect to sprint input
InputManager:ConnectCallback("Sprint", function(isSprinting)
    if isSprinting then
        MovementStateManager:TransitionTo(States.Sprinting)
    else
        MovementStateManager:TransitionTo(States.Walking)
    end
end)
```

---

### Input Suspension

**Menu/Chat Open Detection:**

```lua
InputManager.IsMenuOpen = false
InputManager.IsChatFocused = false
InputManager.IsSettingsOpen = false

function InputManager:IsInputBlocked()
    return self.IsMenuOpen or self.IsChatFocused or self.IsSettingsOpen
end
```

**Automatic Suspension:**
```lua
-- When chat focused
TextChatService.OnChatInputBarFocused:Connect(function()
    InputManager.IsChatFocused = true
    -- Clear all input states
    InputManager.Movement = Vector2.new(0, 0)
    InputManager.IsJumping = false
    InputManager.IsSprinting = false
end)

-- When chat unfocused
TextChatService.OnChatInputBarUnfocused:Connect(function()
    InputManager.IsChatFocused = false
end)
```

---

### Scroll Wheel Slide Input

**Special Handling:**

```lua
function InputManager:HandleScrollWheel(inputObject)
    -- Detect scroll direction
    if inputObject.Position.Z > 0 then
        -- Scroll up
        self.SlideInputStates.ScrollWheel = true
    elseif inputObject.Position.Z < 0 then
        -- Scroll down
        self.SlideInputStates.ScrollWheel = true
    end

    -- Auto-release after 0.1 seconds
    task.delay(0.1, function()
        self.SlideInputStates.ScrollWheel = false
        self:UpdateCrouchState()
    end)
end
```

**Why Auto-Release?**
- Scroll wheel doesn't have "release" event
- Prevents permanent slide state
- Creates "tap to slide" behavior

---

## MOBILE CONTROLS

**File:** `StarterPlayerScripts/Controllers/MobileControls.lua` (300+ lines)

### Virtual Controls

**Components:**
- **Movement Thumbstick** - Circular virtual joystick (bottom-left)
- **Jump Button** - Virtual button (bottom-right)
- **Hit/Attack Button** - Virtual button (bottom-right, above jump)

### Thumbstick Implementation

**Geometry:**
```
┌─────────────────────┐
│                     │
│                     │
│                     │
│                     │
│   ○ ← Movement     │
│  ( )  Thumbstick   │
│                     │
└─────────────────────┘
  Outer ring = max range (50 studs)
  Inner circle = dead zone (10 studs)
```

**Touch Handling:**
```lua
function MobileControls:HandleThumbstickTouch(touchPosition)
    local thumbstickCenter = self.ThumbstickOuter.Position
    local delta = touchPosition - thumbstickCenter

    -- Calculate distance from center
    local distance = delta.Magnitude

    -- Apply dead zone
    if distance < THUMBSTICK_DEAD_ZONE then
        return Vector2.new(0, 0)
    end

    -- Clamp to max range
    local maxRange = THUMBSTICK_OUTER_RADIUS
    if distance > maxRange then
        delta = delta.Unit * maxRange
        distance = maxRange
    end

    -- Normalize to -1 to 1 range
    local normalizedX = delta.X / maxRange
    local normalizedY = delta.Y / maxRange

    return Vector2.new(normalizedX, -normalizedY)  -- Y inverted
end
```

**Visual Feedback:**
```lua
-- Move inner thumbstick circle to touch position
self.ThumbstickInner.Position = UDim2.new(
    0, thumbstickCenter.X + delta.X,
    0, thumbstickCenter.Y + delta.Y
)
```

---

### Touch Input Tracking

**Multi-Touch Support:**
```lua
MobileControls.ActiveTouches = {
    Thumbstick = nil,  -- Touch object or nil
    JumpButton = nil,
    HitButton = nil,
}
```

**Touch Begin:**
```lua
UserInputService.TouchStarted:Connect(function(touch, gameProcessed)
    if gameProcessed then return end

    local touchPosition = touch.Position

    -- Check if touch is over thumbstick
    if self:IsPositionOverThumbstick(touchPosition) then
        self.ActiveTouches.Thumbstick = touch
        return
    end

    -- Check if touch is over jump button
    if self:IsPositionOverButton(touchPosition, self.JumpButton) then
        self.ActiveTouches.JumpButton = touch
        self:OnJumpButtonPressed()
        return
    end

    -- Check if touch is over hit button
    if self:IsPositionOverButton(touchPosition, self.HitButton) then
        self.ActiveTouches.HitButton = touch
        self:OnHitButtonPressed()
        return
    end
end)
```

**Touch Move:**
```lua
UserInputService.TouchMoved:Connect(function(touch, gameProcessed)
    if touch == self.ActiveTouches.Thumbstick then
        -- Update thumbstick position
        local movementVector = self:HandleThumbstickTouch(touch.Position)
        InputManager.Movement = movementVector
    end
end)
```

**Touch End:**
```lua
UserInputService.TouchEnded:Connect(function(touch)
    if touch == self.ActiveTouches.Thumbstick then
        -- Release thumbstick
        self.ActiveTouches.Thumbstick = nil
        InputManager.Movement = Vector2.new(0, 0)
        self:ResetThumbstickVisual()
    elseif touch == self.ActiveTouches.JumpButton then
        -- Release jump
        self.ActiveTouches.JumpButton = nil
        InputManager.IsJumping = false
    end
end)
```

---

### Mobile-Specific Features

**Auto-Sprint:**
```lua
-- Mobile always sprints (no toggle needed)
if InputManager.InputMode == "Mobile" then
    InputManager.IsSprinting = true
end
```

**Button Visual Feedback:**
```lua
function MobileControls:OnJumpButtonPressed()
    -- Visual feedback (scale animation)
    local originalSize = self.JumpButton.Size
    self.JumpButton.Size = originalSize * 0.9

    task.delay(0.1, function()
        self.JumpButton.Size = originalSize
    end)

    -- Fire input callback
    InputManager.IsJumping = true
end
```

**Screen Edge Positioning:**
```lua
-- Position thumbstick at bottom-left corner
self.ThumbstickOuter.Position = UDim2.new(
    0, 80,  -- 80 pixels from left edge
    1, -120  -- 120 pixels above bottom
)

-- Position jump button at bottom-right corner
self.JumpButton.Position = UDim2.new(
    1, -80,  -- 80 pixels from right edge
    1, -120  -- 120 pixels above bottom
)
```

---

## CAMERA SYSTEM

**File:** `StarterPlayerScripts/Controllers/CameraController.lua` (300+ lines)

### First-Person Camera

**Camera Mode:**
```lua
Camera.CameraType = Enum.CameraType.Scriptable
```

**Why Scriptable?**
- Full control over camera position and rotation
- Smooth crouch transitions
- Custom FOV and sensitivity

---

### Camera Angle Tracking

**State Variables:**
```lua
CameraController.AngleX = 0  -- Vertical angle (pitch) in radians
CameraController.AngleY = 0  -- Horizontal angle (yaw) in radians

CameraController.TargetAngleX = 0  -- Target pitch (for smoothing)
CameraController.TargetAngleY = 0  -- Target yaw (for smoothing)
```

**Angle Limits:**
```lua
Config.Controls.Camera.MinVerticalAngle = -80  -- Degrees
Config.Controls.Camera.MaxVerticalAngle = 80   -- Degrees
-- No horizontal limits (360° rotation)
```

---

### Mouse Input

**Mouse Movement:**
```lua
UserInputService.InputChanged:Connect(function(inputObject, gameProcessed)
    if gameProcessed then return end

    if inputObject.UserInputType == Enum.UserInputType.MouseMovement then
        local delta = inputObject.Delta

        -- Update target angles
        local sensitivity = Config.Controls.Camera.MouseSensitivity  -- 0.4

        -- Vertical (pitch) - inverted Y
        self.TargetAngleX = math.clamp(
            self.TargetAngleX - delta.Y * sensitivity * 0.01,
            math.rad(Config.Controls.Camera.MinVerticalAngle),
            math.rad(Config.Controls.Camera.MaxVerticalAngle)
        )

        -- Horizontal (yaw) - not clamped
        self.TargetAngleY = self.TargetAngleY - delta.X * sensitivity * 0.01
    end
end)
```

**Why Inverted Y?**
- Standard FPS convention
- Moving mouse up looks down
- Moving mouse down looks up

---

### Controller Input

**Right Stick:**
```lua
-- Right thumbstick controls camera
if inputObject.KeyCode == Enum.KeyCode.Thumbstick2 then
    local stickX = inputObject.Position.X
    local stickY = inputObject.Position.Y

    -- Apply sensitivity
    local sensitivityX = Config.Controls.Camera.ControllerSensitivityX  -- 6.0
    local sensitivityY = Config.Controls.Camera.ControllerSensitivityY  -- 6.0

    self.RightStickX = stickX * sensitivityX
    self.RightStickY = stickY * sensitivityY
end

-- Update angles in camera loop
function CameraController:UpdateAnglesFromController(deltaTime)
    if math.abs(self.RightStickX) > 0.1 then
        self.TargetAngleY = self.TargetAngleY - self.RightStickX * deltaTime
    end

    if math.abs(self.RightStickY) > 0.1 then
        self.TargetAngleX = math.clamp(
            self.TargetAngleX + self.RightStickY * deltaTime,
            math.rad(Config.Controls.Camera.MinVerticalAngle),
            math.rad(Config.Controls.Camera.MaxVerticalAngle)
        )
    end
end
```

---

### Camera Update Loop

**Runs every frame:**
```lua
RunService.RenderStepped:Connect(function(deltaTime)
    CameraController:UpdateCamera(deltaTime)
end)

function CameraController:UpdateCamera(deltaTime)
    -- 1. Smooth angle transitions
    local smoothness = Config.Controls.Camera.AngleSmoothness  -- 267
    local alpha = math.min(1, smoothness * deltaTime)

    self.AngleX = self.AngleX + (self.TargetAngleX - self.AngleX) * alpha
    self.AngleY = self.AngleY + (self.TargetAngleY - self.AngleY) * alpha

    -- 2. Get character head position
    local character = LocalPlayer.Character
    if not character then return end

    local headPart = CharacterLocations:GetHead(character)
    local headPosition = headPart.Position

    -- 3. Apply crouch offset
    local crouchOffset = self:GetCrouchCameraOffset()
    headPosition = headPosition + Vector3.new(0, crouchOffset, 0)

    -- 4. Calculate camera CFrame
    local cameraRotation = CFrame.Angles(self.AngleX, self.AngleY, 0)
    Camera.CFrame = CFrame.new(headPosition) * cameraRotation

    -- 5. Update FOV
    Camera.FieldOfView = Config.Controls.Camera.FieldOfView  -- 80
end
```

---

### Crouch Camera Transitions

**Purpose:** Smooth camera height changes during crouch/stand

```lua
function CameraController:GetCrouchCameraOffset()
    local isCrouching = MovementStateManager:IsInState("Crouching") or
                        MovementStateManager:IsInState("Sliding")

    local targetOffset = isCrouching and CROUCH_CAMERA_OFFSET or 0

    -- Smooth transition
    local smoothness = Config.Controls.Camera.CrouchSmoothness  -- 10
    local alpha = smoothness * deltaTime

    self.CurrentCrouchOffset = self.CurrentCrouchOffset + (targetOffset - self.CurrentCrouchOffset) * alpha

    return self.CurrentCrouchOffset
end
```

**Configuration:**
```lua
CROUCH_CAMERA_OFFSET = -2  -- Camera drops 2 studs when crouching
```

---

### Mouse Lock System

**File:** `StarterPlayerScripts/Systems/MouseLockManager.lua`

**Purpose:** Centralized mouse lock/unlock request system

```lua
MouseLockManager.UnlockRequests = {}  -- { Chat = true, Settings = true, ... }
```

**Request Unlock:**
```lua
function MouseLockManager:RequestUnlock(requestId)
    self.UnlockRequests[requestId] = true
    self:UpdateLockState()
end

function MouseLockManager:ReleaseUnlock(requestId)
    self.UnlockRequests[requestId] = nil
    self:UpdateLockState()
end

function MouseLockManager:UpdateLockState()
    local shouldUnlock = false

    for requestId, _ in pairs(self.UnlockRequests) do
        shouldUnlock = true
        break
    end

    if shouldUnlock then
        UserInputService.MouseBehavior = Enum.MouseBehavior.Default
    else
        UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
    end
end
```

**Usage:**
```lua
-- When chat opens
MouseLockManager:RequestUnlock("Chat")

-- When chat closes
MouseLockManager:ReleaseUnlock("Chat")
```

**Why Centralized?**
- Prevents conflicts between multiple systems unlocking mouse
- Queue-based (last unlock request wins)
- Easy to debug (see all active unlock requests)

---

## KEYBIND CUSTOMIZATION

**File:** `ReplicatedStorage/Configs/ControlsConfig.lua`

### Keybind Structure

```lua
ControlsConfig.CustomizableKeybinds = {
    {
        Key = "MoveForward",              -- Unique identifier
        Label = "Move Forward",           -- Display name
        DefaultPrimary = Enum.KeyCode.W,  -- Primary keybind
        DefaultSecondary = nil,           -- Optional secondary
        Category = "Movement",            -- Category for UI grouping
    },
    {
        Key = "Jump",
        Label = "Jump",
        DefaultPrimary = Enum.KeyCode.Space,
        DefaultSecondary = nil,
        Category = "Movement",
    },
    {
        Key = "Sprint",
        Label = "Sprint/Slide",
        DefaultPrimary = Enum.KeyCode.LeftShift,
        DefaultSecondary = Enum.KeyCode.RightMouseButton,  -- Alternative
        Category = "Movement",
    },
    -- ... more keybinds
}
```

### Dual-Slot Binding System

**Why Two Slots?**
- Allows primary + alternative keybinds
- Common pattern: LeftShift (primary) + RightMouseButton (alternative) for slide
- Prevents forcing single keybind choice

**Matching Logic:**
```lua
function InputManager:MatchesKeybind(inputKeyCode, keybindKey)
    local keybind = self:GetKeybind(keybindKey)
    if not keybind then return false end

    return inputKeyCode == keybind.Primary or inputKeyCode == keybind.Secondary
end

-- Usage
if InputManager:MatchesKeybind(inputObject.KeyCode, "Sprint") then
    -- Sprint key pressed (either LeftShift or RightMouseButton)
end
```

---

### Adding New Keybinds

**Step 1: Add to ControlsConfig.lua**
```lua
{
    Key = "Inspect",
    Label = "Inspect Weapon",
    DefaultPrimary = Enum.KeyCode.V,
    DefaultSecondary = nil,
    Category = "Weapons",
}
```

**Step 2: Handle in InputManager**
```lua
UserInputService.InputBegan:Connect(function(inputObject, gameProcessed)
    if self:MatchesKeybind(inputObject.KeyCode, "Inspect") then
        -- Fire inspect callback
        for _, callback in ipairs(self.Callbacks["Inspect"]) do
            callback()
        end
    end
end)
```

**Step 3: Connect Callback**
```lua
InputManager:ConnectCallback("Inspect", function()
    WeaponController:InspectWeapon()
end)
```

---

## CONTROLLER SUPPORT

### Button Mapping

| Button | Action | Keybind Key |
|--------|--------|-------------|
| **Left Stick** | Movement | N/A (analog) |
| **Right Stick** | Camera Look | N/A (analog) |
| **A Button** | Jump | "Jump" |
| **B Button** | (Unused) | N/A |
| **X Button** | (Unused) | N/A |
| **Y Button** | (Unused) | N/A |
| **L2 Trigger** | Crouch/Slide | "Crouch" |
| **R2 Trigger** | Attack | "Attack" |
| **Left Bumper** | (Unused) | N/A |
| **Right Bumper** | (Unused) | N/A |

### Controller Input Handling

**Thumbstick Dead Zones:**
```lua
THUMBSTICK_DEAD_ZONE = 0.15  -- Ignore inputs < 15% magnitude
```

**Left Stick (Movement):**
```lua
if inputObject.KeyCode == Enum.KeyCode.Thumbstick1 then
    local stickX = inputObject.Position.X
    local stickY = inputObject.Position.Y

    -- Apply dead zone
    local magnitude = math.sqrt(stickX^2 + stickY^2)
    if magnitude < THUMBSTICK_DEAD_ZONE then
        InputManager.Movement = Vector2.new(0, 0)
        return
    end

    -- Normalize to -1 to 1
    InputManager.Movement = Vector2.new(stickX, -stickY)  -- Y inverted
end
```

**Button Presses:**
```lua
-- A button (Jump)
if inputObject.KeyCode == Enum.KeyCode.ButtonA then
    InputManager.IsJumping = true
end

-- L2 trigger (Crouch)
if inputObject.KeyCode == Enum.KeyCode.ButtonL2 then
    InputManager.SlideInputStates.ControllerCrouch = true
    InputManager:UpdateCrouchState()
end
```

---

## INTEGRATION PATTERNS

### Character Controller Integration

```lua
-- File: StarterPlayerScripts/Controllers/CharacterController.lua

function CharacterController:Init()
    -- Connect to input callbacks
    InputManager:ConnectCallback("Movement", function(direction)
        self.MovementInput = direction
    end)

    InputManager:ConnectCallback("Jump", function(isJumping)
        self.IsJumping = isJumping
    end)

    InputManager:ConnectCallback("Sprint", function(isSprinting)
        if isSprinting then
            MovementStateManager:TransitionTo(States.Sprinting)
        else
            MovementStateManager:TransitionTo(States.Walking)
        end
    end)

    InputManager:ConnectCallback("Crouch", function(isCrouching)
        if isCrouching then
            self:HandleCrouchInput()
        end
    end)
end
```

### Camera-Relative Movement

```lua
function CharacterController:CalculateMovementDirection()
    local movementInput = InputManager.Movement
    if movementInput.Magnitude == 0 then
        return Vector3.new(0, 0, 0)
    end

    -- Get camera facing angle (Y-axis only)
    local cameraYAngle = CameraController.AngleY

    -- Convert input to world-space direction
    local forward = Vector3.new(-math.sin(cameraYAngle), 0, -math.cos(cameraYAngle))
    local right = Vector3.new(math.cos(cameraYAngle), 0, -math.sin(cameraYAngle))

    local direction = (forward * movementInput.Y) + (right * movementInput.X)

    return direction.Unit
end
```

