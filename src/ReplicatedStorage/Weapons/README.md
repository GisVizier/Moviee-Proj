# Weapon System Documentation

## Overview

This is a modular, extensible weapon system. The system supports multiple weapon types (Guns, Melee) with individual configurations and action scripts for each weapon.

## Architecture

### Folder Structure

```
Weapons/
├── Configs/              # Weapon configuration files
│   ├── init.lua          # Config manager (loads all weapon configs)
│   ├── Guns/             # Gun weapon configs
│   │   └── Revolver.lua  # Revolver configuration
│   └── Melee/            # Melee weapon configs
│       └── Knife.lua     # Knife configuration
├── Actions/              # Weapon action scripts
│   ├── Gun/              # Gun weapon actions
│   │   ├── BaseGun.lua   # Shared gun functionality
│   │   └── Revolver/     # Revolver-specific actions
│   │       ├── init.lua  # Main Revolver module
│   │       ├── Equip.lua
│   │       ├── Attack.lua
│   │       ├── Reload.lua
│   │       ├── Unequip.lua
│   │       └── Inspect.lua
│   └── Melee/            # Melee weapon actions
│       ├── BaseMelee.lua # Shared melee functionality
│       └── Knife/        # Knife-specific actions
│           ├── init.lua  # Main Knife module
│           ├── Equip.lua
│           ├── Attack.lua
│           ├── Unequip.lua
│           └── Inspect.lua
└── Managers/             # Weapon management systems
    └── WeaponManager.lua # Central weapon loader and manager
```

## Usage

### Initializing a Weapon

```lua
local Locations = require(ReplicatedStorage.Modules.Locations)
local WeaponManager = require(Locations.Modules.Weapons.Managers.WeaponManager)

-- Initialize a weapon for a player
local weapon = WeaponManager:InitializeWeapon(player, "Gun", "Revolver")
```

### Using Weapon Actions

```lua
-- Equip the weapon
WeaponManager:EquipWeapon(player, weapon)

-- Attack with the weapon
WeaponManager:AttackWeapon(player, weapon)

-- Reload (guns only)
WeaponManager:ReloadWeapon(player, weapon)

-- Inspect the weapon
WeaponManager:InspectWeapon(player, weapon)

-- Unequip the weapon
WeaponManager:UnequipWeapon(player, weapon)
```

### Getting Active Weapon

```lua
local activeWeapon = WeaponManager:GetActiveWeapon(player)
if activeWeapon then
    print("Player has:", activeWeapon.WeaponName)
end
```

## Adding New Weapons

### 1. Create Weapon Config

Create a new config file in the appropriate category folder:

**For Guns:** `Configs/Guns/YourGun.lua`

```lua
local YourGunConfig = {}

YourGunConfig.WeaponInfo = {
    Name = "YourGun",
    Type = "Gun",
    DisplayName = "Your Gun",
    Description = "A description of your gun",
}

YourGunConfig.Damage = {
    BodyDamage = 30,
    HeadshotDamage = 75,
    MinRange = 0,
    MaxRange = 150,
    MinDamageMultiplier = 0.6,
}

YourGunConfig.Ammo = {
    MagSize = 30,
    DefaultReserveAmmo = 90,
    MaxReserveAmmo = 150,
    ReloadTime = 2.0,
    CanInterruptReload = false,
    AutoReload = true,
}

YourGunConfig.FireRate = {
    RPM = 600,
    FireMode = "Auto", -- "Semi", "Auto", or "Burst"
}

-- Add more config sections as needed...

return YourGunConfig
```

**For Melee:** `Configs/Melee/YourMelee.lua`

```lua
local YourMeleeConfig = {}

YourMeleeConfig.WeaponInfo = {
    Name = "YourMelee",
    Type = "Melee",
    DisplayName = "Your Melee Weapon",
    Description = "A description of your melee weapon",
}

YourMeleeConfig.Damage = {
    BodyDamage = 40,
    HeadshotDamage = 90,
}

YourMeleeConfig.Attack = {
    Range = 6,
    AttackRate = 2.0,
    AttackDuration = 0.3,
    AttackTypes = {
        Light = {
            Damage = 40,
            HeadshotDamage = 90,
            Duration = 0.3,
            Cooldown = 0.5,
        },
        Heavy = {
            Damage = 75,
            HeadshotDamage = 140,
            Duration = 0.7,
            Cooldown = 1.0,
        },
    },
}

-- Add more config sections as needed...

return YourMeleeConfig
```

### 2. Register Config in init.lua

Edit `Configs/init.lua` to include your new weapon:

```lua
-- For Guns
WeaponConfig.Guns = {
    Revolver = require(WeaponConfigsFolder.Guns.Revolver),
    YourGun = require(WeaponConfigsFolder.Guns.YourGun), -- Add this line
}

-- For Melee
WeaponConfig.Melee = {
    Knife = require(WeaponConfigsFolder.Melee.Knife),
    YourMelee = require(WeaponConfigsFolder.Melee.YourMelee), -- Add this line
}
```

### 3. Create Weapon Action Scripts

Create a folder for your weapon in the appropriate category:

**For Guns:** `Actions/Gun/YourGun/`
**For Melee:** `Actions/Melee/YourMelee/`

Create the following scripts in your weapon folder:

#### init.lua (Main Module)

```lua
local YourWeapon = {}
local Locations = require(ReplicatedStorage.Modules.Locations)
local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun) -- Or BaseMelee

function YourWeapon.Initialize(weaponInstance)
    -- Initialize weapon-specific state
    weaponInstance.State.CustomProperty = 0
    print("[YourWeapon] Initialized")
end

return YourWeapon
```

#### Equip.lua

```lua
local Equip = {}

function Equip.Execute(weaponInstance)
    local config = weaponInstance.Config
    print("[YourWeapon] Equipping")

    -- TODO: Play equip animation
    -- TODO: Spawn weapon model

    weaponInstance.State.Equipped = true
    task.wait(config.Timing.EquipTime)
end

return Equip
```

#### Attack.lua

```lua
local Attack = {}
local Locations = require(ReplicatedStorage.Modules.Locations)
local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun) -- Or BaseMelee

function Attack.Execute(weaponInstance)
    if not BaseGun.CanFire(weaponInstance) then -- Or BaseMelee.CanAttack
        return
    end

    print("[YourWeapon] Attacking")

    -- TODO: Implement attack logic
    -- TODO: Hit detection
    -- TODO: Damage application

    weaponInstance.State.IsAttacking = true
    BaseGun.ConsumeAmmo(weaponInstance, 1) -- For guns only

    task.wait(0.1)
    weaponInstance.State.IsAttacking = false
end

return Attack
```

#### Reload.lua (Guns Only)

```lua
local Reload = {}
local Locations = require(ReplicatedStorage.Modules.Locations)
local BaseGun = require(Locations.Modules.Weapons.Actions.Gun.BaseGun)

function Reload.Execute(weaponInstance)
    if not BaseGun.CanReload(weaponInstance) then
        return
    end

    print("[YourWeapon] Reloading")

    weaponInstance.State.IsReloading = true
    task.wait(weaponInstance.Config.Ammo.ReloadTime)

    BaseGun.PerformReload(weaponInstance)
    weaponInstance.State.IsReloading = false
end

return Reload
```

#### Unequip.lua

```lua
local Unequip = {}

function Unequip.Execute(weaponInstance)
    print("[YourWeapon] Unequipping")

    -- TODO: Remove weapon model

    weaponInstance.State.Equipped = false
    task.wait(weaponInstance.Config.Timing.UnequipTime)
end

return Unequip
```

#### Inspect.lua

```lua
local Inspect = {}

function Inspect.Execute(weaponInstance)
    if weaponInstance.State.IsReloading or weaponInstance.State.IsAttacking then
        return
    end

    print("[YourWeapon] Inspecting")

    -- TODO: Play inspect animation

    task.wait(weaponInstance.Config.Timing.InspectTime)
end

return Inspect
```

### 4. Update Locations.lua

Edit [Locations.lua](d:\MovieeProj\src\ReplicatedStorage\Modules\Locations.lua#L233-L240) to include your new weapon:

```lua
Weapons = {
    Configs = weaponConfigsFolder,
    Managers = weaponManagersFolder and {
        WeaponManager = weaponManagersFolder.WeaponManager,
    } or {},
    Actions = {
        Gun = gunActionsFolder and {
            BaseGun = gunActionsFolder.BaseGun,
            Revolver = gunActionsFolder.Revolver,
            YourGun = gunActionsFolder.YourGun, -- Add this line
        } or {},
        Melee = meleeActionsFolder and {
            BaseMelee = meleeActionsFolder.BaseMelee,
            Knife = meleeActionsFolder.Knife,
            YourMelee = meleeActionsFolder.YourMelee, -- Add this line
        } or {},
    },
},
```

## Configuration Reference

### Gun Configuration Structure

- **WeaponInfo**: Name, type, display name, description
- **Damage**: Body damage, headshot damage, range falloff
- **Ammo**: Magazine size, reserve ammo, reload settings
- **FireRate**: RPM, fire mode (Semi/Auto/Burst), burst settings
- **Accuracy**: Hip fire spread, ADS spread, recoil
- **Timing**: Equip/unequip/inspect durations
- **Effects**: Muzzle flash, shell ejection, camera shake
- **Audio**: Sound IDs and volumes

### Melee Configuration Structure

- **WeaponInfo**: Name, type, display name, description
- **Damage**: Body damage, headshot damage, backstab damage
- **Attack**: Range, attack rate, attack types (Light/Heavy)
- **Timing**: Equip/unequip/inspect durations
- **Effects**: Hit effects, camera shake, trail effects
- **Audio**: Sound IDs and volumes

## Base Classes

### BaseGun

Provides shared functionality for all guns:

- `CanFire(weaponInstance)` - Check if gun can fire
- `CanReload(weaponInstance)` - Check if gun can reload
- `CalculateDamage(weaponInstance, distance, isHeadshot)` - Calculate damage with falloff
- `GetFireCooldown(weaponInstance)` - Get cooldown between shots
- `ConsumeAmmo(weaponInstance, amount)` - Consume ammo from magazine
- `PerformReload(weaponInstance)` - Transfer ammo from reserve to magazine

### BaseMelee

Provides shared functionality for all melee weapons:

- `CanAttack(weaponInstance)` - Check if weapon can attack
- `CalculateDamage(weaponInstance, isHeadshot, attackType)` - Calculate damage
- `IsBackstab(weaponInstance, attackerPos, targetPos, targetLookVector)` - Check backstab
- `GetAttackCooldown(weaponInstance, attackType)` - Get attack cooldown
- `GetAttackDuration(weaponInstance, attackType)` - Get attack duration
- `PerformHitDetection(weaponInstance, attackerPos, attackDirection)` - Raycast hit detection

## Weapon Instance Structure

Each weapon instance contains:

```lua
{
    Player = player,              -- The player who owns the weapon
    WeaponType = "Gun",           -- "Gun" or "Melee"
    WeaponName = "Revolver",      -- Name of the weapon
    Config = { ... },             -- The weapon's configuration
    Module = { ... },             -- The weapon's main module
    State = {
        Equipped = false,         -- Is weapon equipped?
        CurrentAmmo = 6,          -- Current ammo in magazine (guns only)
        ReserveAmmo = 36,         -- Reserve ammo (guns only)
        IsReloading = false,      -- Is weapon reloading? (guns only)
        IsAttacking = false,      -- Is weapon attacking?
        -- Custom state properties can be added in Initialize
    },
}
```

## Next Steps

The current weapon system provides the framework and structure. To make it fully functional, you need to implement:

1. **Player Health System** - Track player health and apply damage
2. **Hit Detection** - Raycast/hitbox systems for guns and melee
3. **Weapon Models** - 3D weapon models and attachments
4. **Animations** - Equip, attack, reload, inspect animations
5. **Visual Effects** - Muzzle flashes, bullet trails, hit effects
6. **Audio** - Weapon sounds (fire, reload, equip, etc.)
7. **Network Replication** - RemoteEvents for client-server communication
8. **Weapon Swapping** - Inventory and weapon switching system
9. **UI Elements** - Ammo counter, crosshair, hit markers

## Best Practices

1. **Always use Locations registry** for module paths
2. **Use base classes** (BaseGun, BaseMelee) for shared functionality
3. **Keep configs separate** from logic for easy balancing
4. **Use TODO comments** to mark unimplemented features
5. **Test each weapon** independently before integration
6. **Follow naming conventions** (UpperCamelCase for modules)
