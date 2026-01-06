# PROJECT DOCUMENTATION

> **Complete technical documentation for this Roblox FPS hero shooter project.**

---

## 📚 DOCUMENTATION INDEX

### Getting Started

1. **[ARCHITECTURE_OVERVIEW.md](ARCHITECTURE_OVERVIEW.md)** - **START HERE**
   - High-level system overview
   - Architecture diagrams
   - Data flow explanations
   - Development patterns
   - Onboarding guide for new developers

### Core Systems

2. **[CHARACTER_SYSTEM.md](CHARACTER_SYSTEM.md)**
   - Character spawning flow (server + client)
   - Character model structure and hierarchy
   - Weld setup and physics constraints
   - Network ownership patterns
   - Death and respawn mechanics
   - Troubleshooting guide

3. **[NETWORK_REPLICATION.md](NETWORK_REPLICATION.md)**
   - RemoteEvent management system
   - Character state replication (60Hz)
   - Compression system (Sera integration)
   - Interpolation and smoothing
   - Anti-cheat architecture
   - Bandwidth optimization

4. **[MOVEMENT_SYSTEMS.md](MOVEMENT_SYSTEMS.md)**
   - Movement state manager (Walking/Sprinting/Crouching/Sliding)
   - VectorForce and AlignOrientation physics
   - Ground detection (5-point raycast)
   - Sliding system with buffering
   - Wall jump mechanics
   - Integration patterns

5. **[WEAPON_SYSTEM_SETUP.md](WEAPON_SYSTEM_SETUP.md)**
   - Weapon configuration
   - Hit validation and damage application
   - Hitscan system
   - Server-side validation
   - Auto-equip system

6. **[INPUT_AND_CAMERA.md](INPUT_AND_CAMERA.md)**
   - InputManager architecture (multi-platform)
   - Mobile controls (virtual thumbsticks/buttons)
   - Camera system (first-person, mouse lock)
   - Keybind customization
   - Controller support
   - Last-key-wins priority system

7. **[ANIMATION_AND_RAGDOLL.md](ANIMATION_AND_RAGDOLL.md)**
   - Animation controller and preloading
   - State-based animation system
   - Directional animations
   - Animation replication (enum compression)
   - Rig management (alive vs dead)
   - Ragdoll system (BallSocketConstraints)
   - Rig rotation and tilting

### Advanced Topics

8. **[ANTICHEAT_INTEGRATION.md](ANTICHEAT_INTEGRATION.md)**
   - Position validation system
   - Speed and teleport detection
   - Lag compensation and frame history
   - Server correction implementation
   - Violation tracking and banning
   - Testing and tuning guide

9. **[SERA_INTEGRATION.md](SERA_INTEGRATION.md)** *(if exists)*
   - Buffer serialization library
   - Schema definitions
   - Performance optimization
   - Integration examples

---

## 🎯 QUICK NAVIGATION

### By Role

**New Developer?**
1. Read [ARCHITECTURE_OVERVIEW.md](ARCHITECTURE_OVERVIEW.md)
2. Read [CHARACTER_SYSTEM.md](CHARACTER_SYSTEM.md)
3. Set up local environment (Rojo + Rokit)
4. Try spawning a character in Studio

**Working on Movement?**
- [MOVEMENT_SYSTEMS.md](MOVEMENT_SYSTEMS.md) - Movement mechanics
- [CHARACTER_SYSTEM.md](CHARACTER_SYSTEM.md) - Character physics

**Working on Networking?**
- [NETWORK_REPLICATION.md](NETWORK_REPLICATION.md) - State synchronization
- [ANTICHEAT_INTEGRATION.md](ANTICHEAT_INTEGRATION.md) - Anti-cheat

**Working on Combat?**
- [WEAPON_SYSTEM_SETUP.md](../WEAPON_SYSTEM_SETUP.md) - Weapon systems
- [ANTICHEAT_INTEGRATION.md](ANTICHEAT_INTEGRATION.md) - Hit validation

### By Topic

**Character Lifecycle:**
- Spawning: [CHARACTER_SYSTEM.md § Character Spawning Flow](CHARACTER_SYSTEM.md#character-spawning-flow)
- Setup: [CHARACTER_SYSTEM.md § Client-Side Setup](CHARACTER_SYSTEM.md#client-side-setup)
- Death: [CHARACTER_SYSTEM.md § Death and Respawn](CHARACTER_SYSTEM.md#death-and-respawn)

**Movement:**
- States: [MOVEMENT_SYSTEMS.md § Movement State Manager](MOVEMENT_SYSTEMS.md#movement-state-manager)
- Physics: [MOVEMENT_SYSTEMS.md § Physics Implementation](MOVEMENT_SYSTEMS.md#physics-implementation)
- Sliding: [MOVEMENT_SYSTEMS.md § Sliding System](MOVEMENT_SYSTEMS.md#sliding-system)

**Networking:**
- Events: [NETWORK_REPLICATION.md § RemoteEvent Management](NETWORK_REPLICATION.md#remoteevent-management)
- Replication: [NETWORK_REPLICATION.md § Character State Replication](NETWORK_REPLICATION.md#character-state-replication)
- Compression: [NETWORK_REPLICATION.md § Compression System](NETWORK_REPLICATION.md#compression-system)

**Anti-Cheat:**
- Position validation: [ANTICHEAT_INTEGRATION.md § Position Validation System](ANTICHEAT_INTEGRATION.md#position-validation-system)
- Lag compensation: [ANTICHEAT_INTEGRATION.md § Lag Compensation](ANTICHEAT_INTEGRATION.md#lag-compensation)
- Implementation: [ANTICHEAT_INTEGRATION.md § Implementation Checklist](ANTICHEAT_INTEGRATION.md#implementation-checklist)

---

## 📖 DOCUMENTATION STATISTICS

| Document | Word Count | Topics Covered |
|----------|-----------|----------------|
| ARCHITECTURE_OVERVIEW.md | ~5,500 words | System diagrams, data flow, patterns, onboarding |
| CHARACTER_SYSTEM.md | ~4,200 words | Spawning, setup, welds, network ownership, death |
| NETWORK_REPLICATION.md | ~5,800 words | Events, compression, interpolation, anti-cheat |
| MOVEMENT_SYSTEMS.md | ~6,200 words | States, physics, sliding, wall jumping, ground detection |
| ANTICHEAT_INTEGRATION.md | ~4,500 words | Validation, lag compensation, corrections, banning |
| **TOTAL** | **~26,200 words** | **138 Lua files documented** |

---

## 🔑 KEY CONCEPTS

### Critical Patterns

**1. Module Imports (REQUIRED):**
```lua
-- ✅ CORRECT - Uses Locations registry
local Locations = require(ReplicatedStorage.Modules.Locations)
local MovementUtils = require(Locations.Modules.Systems.Movement.MovementUtils)

-- ❌ WRONG - Hardcoded paths
local MovementUtils = require(ReplicatedStorage.Systems.Movement.MovementUtils)
```

**2. Character Setup Order (REQUIRED):**
```
1. Server creates minimal Humanoid model
2. Client receives CharacterSpawned event
3. Client calls CrouchUtils:SetupLegacyWelds()
4. Client calls MovementUtils:SetupPhysicsConstraints()
5. Client calls CharacterUtils:ApplyNetworkOwnership()
6. Client initializes systems (MovementStateManager, AnimationController)
7. Client fires CharacterSetupComplete
```

**3. Network Event Types:**
```
High-frequency (60Hz): UnreliableRemoteEvent (CharacterStateUpdate)
Critical (death, damage): RemoteEvent (reliable)
```

**4. Physics Updates:**
```lua
-- ✅ CORRECT - Use VectorForce
vectorForce.Force = direction * speed * MOVEMENT_FORCE

-- ❌ WRONG - Never set velocity directly
primaryPart.Velocity = newVelocity  -- BREAKS PHYSICS!
```

---

## 🛠️ COMMON DEVELOPMENT TASKS

### Adding a New Movement Feature

1. Update `GameplayConfig.lua` with new settings
2. Modify/add system in `Systems/Movement/`
3. Update `MovementStateManager` if new state needed
4. Test in Roblox Studio
5. Document in `MOVEMENT_SYSTEMS.md`

### Adding a Network Event

1. Add to `EVENT_DEFINITIONS` in `RemoteEvents.lua`
   - Set `unreliable = true` for high-frequency (>10Hz)
   - Set `unreliable = false` for critical events
2. Connect server handler in appropriate Service
3. Connect client handler in appropriate Controller
4. Document in `NETWORK_REPLICATION.md`

### Enabling Anti-Cheat

1. Uncomment `ValidateStateUpdate` in `ServerReplicator.lua`
2. Configure thresholds in `ReplicationConfig.AntiCheat`
3. Test with exploits and normal gameplay
4. Tune thresholds to minimize false positives
5. See full guide: [ANTICHEAT_INTEGRATION.md](ANTICHEAT_INTEGRATION.md)

---

## ⚠️ CRITICAL WARNINGS

### Character System

- **ALWAYS** assign `player.Character = characterModel` on server (required for voice chat)
- **NEVER** skip network ownership setup (causes stuttery movement)
- **NEVER** set velocity directly (use VectorForce)
- **ALWAYS** follow setup order (welds → constraints → ownership)

### Network Replication

- **HIGH-FREQUENCY** events (>10Hz) MUST use `UnreliableRemoteEvent`
- **CRITICAL** events (death, damage, corrections) MUST use `RemoteEvent` (reliable)
- **NEVER** send uncompressed data at 60Hz (use Sera compression)

### Movement Physics

- **NEVER** set `CFrame` or `Velocity` during movement (use constraints)
- **ALWAYS** read velocity via `AssemblyLinearVelocity` (don't set)
- **ONLY** Root part has physics (all others welded to it)

### Anti-Cheat

- **PRODUCTION** builds MUST have validation enabled (uncomment in ServerReplicator)
- **THRESHOLDS** must account for latency (use 25% tolerance minimum)
- **SERVER CORRECTIONS** must be reliable events (not unreliable)

---

## 📝 CONTRIBUTING TO DOCUMENTATION

### When to Update Docs

- Added new system or feature
- Changed critical architecture pattern
- Fixed bug with non-obvious cause
- Added new configuration option
- Modified network replication

### How to Update Docs

1. Identify affected documentation file
2. Add/update relevant section
3. Update "Last Updated" timestamp at bottom
4. Update README.md index if new file added
5. Run Selene linter: `selene src/`
6. Commit with descriptive message

### Documentation Style Guide

- Use clear headings (H1 for title, H2 for sections, H3 for subsections)
- Include code examples for all patterns
- Mark critical patterns with ⚠️
- Use ✅/❌ for correct/wrong code examples
- Include file paths for all code references
- Add tables for comparisons and summaries
- Keep language concise and technical

---

## 🔗 EXTERNAL RESOURCES

### Roblox Documentation

- [VectorForce](https://create.roblox.com/docs/reference/engine/classes/VectorForce)
- [AlignOrientation](https://create.roblox.com/docs/reference/engine/classes/AlignOrientation)
- [UnreliableRemoteEvent](https://create.roblox.com/docs/reference/engine/classes/UnreliableRemoteEvent)
- [Network Ownership](https://create.roblox.com/docs/physics/network-ownership)

### Project Tools

- [Rojo Documentation](https://rojo.space/docs/)
- [Rokit Tool Manager](https://github.com/rojo-rbx/rokit)
- [Selene Linter](https://kampfkarren.github.io/selene/)
- [Sera Serialization](https://github.com/znotfireman/sera) *(external library)*

---

## 📊 PROJECT OVERVIEW

| Metric | Value |
|--------|-------|
| **Total Lua Files** | 138 files |
| **Lines of Code** | ~15,000+ lines |
| **Documentation Files** | 6 files |
| **Documentation Words** | ~26,200 words |
| **Network Update Rate** | 60 Hz (both directions) |
| **Bandwidth per Player** | ~2.4 KB/s (moving) |
| **Max Players Tested** | 20+ players |

---

## 🎓 LEARNING PATH

### Week 1: Fundamentals
- Day 1-2: Read ARCHITECTURE_OVERVIEW.md
- Day 3-4: Read CHARACTER_SYSTEM.md
- Day 5-7: Set up environment, spawn character, explore code

### Week 2: Movement & Physics
- Day 1-3: Read MOVEMENT_SYSTEMS.md
- Day 4-5: Implement simple movement modification
- Day 6-7: Test sliding and wall jump systems

### Week 3: Networking
- Day 1-3: Read NETWORK_REPLICATION.md
- Day 4-5: Trace state replication in debugger
- Day 6-7: Implement new network event

### Week 4: Advanced Topics
- Day 1-3: Read ANTICHEAT_INTEGRATION.md
- Day 4-5: Enable and test anti-cheat
- Day 6-7: Read WEAPON_SYSTEM_SETUP.md (if applicable)

---

## ❓ FAQ

**Q: Where do I start?**
A: Read [ARCHITECTURE_OVERVIEW.md](ARCHITECTURE_OVERVIEW.md) first for the big picture.

**Q: How do I spawn a character?**
A: See [CHARACTER_SYSTEM.md § Character Spawning Flow](CHARACTER_SYSTEM.md#character-spawning-flow)

**Q: Why is my character not moving smoothly?**
A: Check [CHARACTER_SYSTEM.md § Troubleshooting](CHARACTER_SYSTEM.md#troubleshooting)

**Q: How do I add a new network event?**
A: See [NETWORK_REPLICATION.md § RemoteEvent Management](NETWORK_REPLICATION.md#remoteevent-management)

**Q: How do I enable anti-cheat?**
A: See [ANTICHEAT_INTEGRATION.md § Implementation Checklist](ANTICHEAT_INTEGRATION.md#implementation-checklist)

**Q: What are the movement states?**
A: See [MOVEMENT_SYSTEMS.md § Movement State Manager](MOVEMENT_SYSTEMS.md#movement-state-manager)

**Q: How does sliding work?**
A: See [MOVEMENT_SYSTEMS.md § Sliding System](MOVEMENT_SYSTEMS.md#sliding-system)

**Q: How is data compressed?**
A: See [NETWORK_REPLICATION.md § Compression System](NETWORK_REPLICATION.md#compression-system)
