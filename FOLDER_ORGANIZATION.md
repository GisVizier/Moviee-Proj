# Folder Organization Guide - Drag & Drop Ready

## 📁 Simple Folder Structure

```
src/
├── 📦 ReplicatedStorage/          # Shared between client & server
│   ├── 📋 Configs/                # ALL CONFIGURATION FILES
│   │   ├── GameplayConfig.lua     # Movement, physics, character
│   │   ├── ControlsConfig.lua     # Input, camera, keybinds
│   │   ├── SystemConfig.lua       # Network, debug, logging
│   │   ├── HealthConfig.lua       # Health system
│   │   ├── AnimationConfig.lua    # Animation IDs
│   │   ├── WeaponConfig.lua       # Weapon settings
│   │   ├── LoadoutConfig.lua      # Weapon slots
│   │   ├── ViewmodelConfig.lua    # First-person viewmodel
│   │   ├── ReplicationConfig.lua  # Network replication
│   │   ├── RoundConfig.lua        # Round system
│   │   ├── InteractableConfig.lua # Interactions
│   │   └── AudioConfig.lua        # Sound settings
│   │
│   ├── 🔧 Core/                   # CORE SYSTEMS (load first)
│   │   ├── Modules/
│   │   │   ├── Locations.lua      # ⚠️ PATH REGISTRY (required by everything)
│   │   │   └── RemoteEvents.lua   # Network events
│   │   └── Systems/
│   │       └── Core/
│   │           ├── LogService.lua         # Logging system
│   │           ├── ConfigCache.lua        # Config loader
│   │           ├── SoundManager.lua       # Audio system
│   │           ├── MouseLockManager.lua   # Mouse lock
│   │           └── UserSettings.lua       # User preferences
│   │
│   ├── 🎮 Gameplay/              # GAMEPLAY SYSTEMS
│   │   ├── Movement/              # Movement system (drag & drop ready)
│   │   │   ├── MovementStateManager.lua
│   │   │   ├── MovementUtils.lua
│   │   │   ├── SlidingSystem.lua
│   │   │   ├── SlidingBuffer.lua
│   │   │   ├── SlidingPhysics.lua
│   │   │   ├── SlidingState.lua
│   │   │   └── WallJumpUtils.lua
│   │   │
│   │   ├── Character/             # Character system (drag & drop ready)
│   │   │   ├── CharacterLocations.lua
│   │   │   ├── CharacterUtils.lua
│   │   │   ├── CrouchUtils.lua
│   │   │   ├── RagdollSystem.lua
│   │   │   ├── RigManager.lua
│   │   │   └── RigRotationUtils.lua
│   │   │
│   │   ├── Weapons/               # Weapon system (drag & drop ready)
│   │   │   ├── Actions/
│   │   │   │   ├── Gun/
│   │   │   │   └── Melee/
│   │   │   ├── Configs/
│   │   │   ├── Managers/
│   │   │   └── Systems/
│   │   │
│   │   └── Round/                 # Round system (drag & drop ready)
│   │       ├── PlayerStateManager.lua
│   │       ├── NPCStateManager.lua
│   │       └── CombinedStateManager.lua
│   │
│   ├── 🛠️ Utils/                  # UTILITY FUNCTIONS (pure helpers)
│   │   ├── MathUtils.lua
│   │   ├── NumberUtils.lua
│   │   ├── TableUtils.lua
│   │   ├── TimerUtils.lua
│   │   ├── AsyncUtils.lua
│   │   ├── PartUtils.lua
│   │   ├── WeldUtils.lua
│   │   ├── CollisionUtils.lua
│   │   ├── WallDetectionUtils.lua
│   │   ├── CompressionUtils.lua
│   │   ├── ValidationUtils.lua
│   │   ├── PathUtils.lua
│   │   ├── ConfigValidator.lua
│   │   ├── DebugPrint.lua
│   │   ├── InputDisplayUtil.lua
│   │   ├── SlideDirectionDetector.lua
│   │   ├── WalkDirectionDetector.lua
│   │   ├── WallBoostDirectionDetector.lua
│   │   ├── ServiceLoader.lua      # Module loader
│   │   ├── ServiceRegistry.lua    # Service registry
│   │   └── Sera/                  # Serialization library
│   │
│   └── Assets/                    # Game assets
│
├── 🖥️ ServerScriptService/        # SERVER-ONLY CODE
│   ├── Initializer.server.lua     # Server entry point
│   └── Services/                  # Server services (drag & drop ready)
│       ├── LogServiceInitializer.lua
│       ├── GarbageCollectorService.lua
│       ├── CollisionGroupService.lua
│       ├── CharacterService.lua
│       ├── ServerReplicator.lua
│       ├── AnimationService.lua
│       ├── NPCService.lua
│       ├── RoundService.lua
│       ├── WeaponHitService.lua
│       ├── ArmReplicationService.lua
│       └── InventoryService.lua
│
├── 💾 ServerStorage/              # SERVER-ONLY STORAGE
│   ├── Models/                    # Character templates
│   ├── Maps/                      # Map assets
│   └── Modules/                   # Server modules
│       ├── MapSelector.lua
│       ├── MapLoader.lua
│       ├── SpawnManager.lua
│       ├── DisconnectBuffer.lua
│       └── Phases/                # Round phases
│
└── 🎯 StarterPlayerScripts/       # CLIENT-ONLY CODE
    ├── Initializer.client.lua      # Client entry point
    ├── Controllers/                # Client controllers (drag & drop ready)
    │   ├── InputManager.lua       # Input handling
    │   ├── CameraController.lua    # Camera system
    │   ├── CharacterController.lua # Main character controller
    │   ├── CharacterSetup.lua      # Character initialization
    │   ├── ClientCharacterSetup.lua # Visual character setup
    │   ├── AnimationController.lua # Animation playback
    │   ├── WeaponController.lua    # Weapon handling
    │   ├── ViewmodelController.lua # First-person viewmodel
    │   ├── InventoryController.lua # Weapon switching
    │   ├── RagdollController.lua   # Ragdoll system
    │   ├── InteractableController.lua # Interactions
    │   └── MovementInputProcessor.lua # Movement input
    │
    ├── Systems/                    # Client systems (drag & drop ready)
    │   ├── Replication/            # Network replication
    │   │   ├── ClientReplicator.lua   # Send to server
    │   │   ├── RemoteReplicator.lua   # Receive from server
    │   │   └── ReplicationDebugger.lua # Debug tools
    │   └── Viewmodel/              # Viewmodel system
    │
    └── UI/                         # User interface (drag & drop ready)
        ├── UIManager.lua
        ├── MobileControls.lua
        └── ChatMonitor.lua
```

## 🎯 Drag & Drop Ready Folders

### ✅ These folders can be moved independently:

1. **Movement/** - Complete movement system
   - Walking, sprinting, crouching, sliding
   - Wall jumping
   - Physics calculations
   - **Location:** `ReplicatedStorage/Gameplay/Movement/`

2. **Character/** - Complete character system
   - Character creation
   - Health system
   - Crouch mechanics
   - Ragdoll system
   - Rig management
   - **Location:** `ReplicatedStorage/Gameplay/Character/`

3. **Weapons/** - Complete weapon system
   - Weapon types (Guns, Melee)
   - Weapon actions
   - Hit registration
   - **Location:** `ReplicatedStorage/Gameplay/Weapons/`

4. **Replication/** - Network replication
   - Client-to-server updates
   - Server-to-client broadcasting
   - Interpolation
   - **Location:** `StarterPlayerScripts/Systems/Replication/`

5. **Services/** - Server services
   - Character spawning
   - Damage validation
   - Round management
   - **Location:** `ServerScriptService/Services/`

6. **Controllers/** - Client controllers
   - Input handling
   - Camera control
   - Character control
   - **Location:** `StarterPlayerScripts/Controllers/`

## 📝 Quick Reference

### What Goes Where?

| Category | Location | Purpose |
|----------|----------|---------|
| **Configs** | `ReplicatedStorage/Configs/` | All configuration files |
| **Core Systems** | `ReplicatedStorage/Core/` | Logging, config, sound (load first) |
| **Gameplay** | `ReplicatedStorage/Gameplay/` | Movement, character, weapons |
| **Utils** | `ReplicatedStorage/Utils/` | Helper functions |
| **Server Code** | `ServerScriptService/Services/` | Server-only logic |
| **Client Code** | `StarterPlayerScripts/Controllers/` | Client-only logic |
| **Network** | `StarterPlayerScripts/Systems/Replication/` | Network sync |

## 🔄 Migration Notes

**Current Structure → New Structure:**
- `ReplicatedStorage/Systems/Movement/` → `ReplicatedStorage/Gameplay/Movement/`
- `ReplicatedStorage/Systems/Character/` → `ReplicatedStorage/Gameplay/Character/`
- `ReplicatedStorage/Systems/Round/` → `ReplicatedStorage/Gameplay/Round/`
- `ReplicatedStorage/Systems/Core/` → `ReplicatedStorage/Core/Systems/Core/`
- `ReplicatedStorage/Modules/` → `ReplicatedStorage/Core/Modules/`
- `ReplicatedStorage/Weapons/` → `ReplicatedStorage/Gameplay/Weapons/`

## ⚠️ Important Notes

1. **Locations.lua** - Must stay in `ReplicatedStorage/Core/Modules/` (everything depends on it)
2. **Configs/** - Keep all configs together for easy access
3. **Core/** - Load first (logging, config, paths)
4. **Gameplay/** - All gameplay systems grouped together
5. **Utils/** - Pure helper functions (no state)

## 🚀 Benefits

✅ **Clear Organization** - Related files grouped together
✅ **Drag & Drop Ready** - Folders can be moved independently
✅ **Easy to Understand** - Logical grouping
✅ **Easy to Find** - Everything has a clear location
✅ **Easy to Maintain** - Related code stays together

