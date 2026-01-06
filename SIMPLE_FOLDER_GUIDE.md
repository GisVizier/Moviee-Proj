# Simple Folder Guide - Easy to Understand

## 🎯 Quick Reference: Where Everything Is

### 📋 Configuration Files
**Location:** `ReplicatedStorage/Configs/`
- All game settings in one place
- Easy to find and modify
- **Drag & Drop:** Keep together

### 🎮 Gameplay Systems
**Location:** `ReplicatedStorage/Systems/`

#### Movement System
- **Folder:** `Systems/Movement/`
- **What it does:** Walking, sprinting, crouching, sliding, wall jumping
- **Drag & Drop:** ✅ Entire folder can be moved

#### Character System  
- **Folder:** `Systems/Character/`
- **What it does:** Character creation, health, ragdoll, rigs
- **Drag & Drop:** ✅ Entire folder can be moved

#### Round System
- **Folder:** `Systems/Round/`
- **What it does:** Round management, player states
- **Drag & Drop:** ✅ Entire folder can be moved

#### Weapon System
- **Folder:** `Weapons/` (at ReplicatedStorage root)
- **What it does:** All weapons, shooting, hit detection
- **Drag & Drop:** ✅ Entire folder can be moved

### 🔧 Core Systems
**Location:** `ReplicatedStorage/Systems/Core/`
- **What it does:** Logging, config loading, sound, mouse lock
- **Drag & Drop:** ⚠️ Don't move (everything depends on it)

### 🛠️ Utilities
**Location:** `ReplicatedStorage/Utils/`
- **What it does:** Helper functions (math, validation, etc.)
- **Drag & Drop:** ✅ Can be moved (but keep together)

### 🖥️ Server Code
**Location:** `ServerScriptService/Services/`
- **What it does:** Server-only logic (spawning, damage, rounds)
- **Drag & Drop:** ✅ Each service is independent

### 🎯 Client Code
**Location:** `StarterPlayerScripts/`

#### Controllers
- **Folder:** `Controllers/`
- **What it does:** Input, camera, character control, weapons
- **Drag & Drop:** ✅ Each controller is independent

#### Network Replication
- **Folder:** `Systems/Replication/`
- **What it does:** Network sync between clients
- **Drag & Drop:** ✅ Entire folder can be moved

#### UI
- **Folder:** `UI/`
- **What it does:** User interface, mobile controls
- **Drag & Drop:** ✅ Entire folder can be moved

## 📦 Drag & Drop Ready Folders

These folders work independently and can be moved:

1. ✅ **Movement/** - Complete movement system
2. ✅ **Character/** - Complete character system  
3. ✅ **Weapons/** - Complete weapon system
4. ✅ **Round/** - Round management system
5. ✅ **Replication/** - Network sync system
6. ✅ **Services/** - Server services (each independent)
7. ✅ **Controllers/** - Client controllers (each independent)
8. ✅ **UI/** - User interface system
9. ✅ **Utils/** - Utility functions

## 🚫 Don't Move These

- ⚠️ **Core/** - Everything depends on it
- ⚠️ **Modules/** - Contains Locations.lua (path registry)
- ⚠️ **Configs/** - Keep together for easy access

## 🎯 Simple Rules

1. **Configs** → All in one folder
2. **Gameplay** → Movement, Character, Weapons, Round
3. **Core** → Logging, paths, config loading
4. **Utils** → Helper functions
5. **Server** → Server-only code
6. **Client** → Client-only code

## 📝 Finding Things

| What you need | Where to look |
|---------------|---------------|
| Change movement speed | `Configs/GameplayConfig.lua` |
| Change camera settings | `Configs/ControlsConfig.lua` |
| Movement code | `Systems/Movement/` |
| Character code | `Systems/Character/` |
| Weapon code | `Weapons/` |
| Server logic | `ServerScriptService/Services/` |
| Client logic | `StarterPlayerScripts/Controllers/` |
| Network code | `StarterPlayerScripts/Systems/Replication/` |

## ✅ Current Structure is Good!

Your current folder structure is already well-organized:
- ✅ Related files are grouped together
- ✅ Clear separation between client/server
- ✅ Configs are centralized
- ✅ Systems are modular

**No reorganization needed!** Just use this guide to understand where everything is.

