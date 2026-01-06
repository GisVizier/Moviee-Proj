# Gun Creation Tool

This directory contains tools for automating gun creation in this project.

## Auto-Discovery System

The gun system now features **automatic discovery** - you no longer need to manually register guns in `Locations.lua` or `WeaponConfig/init.lua`!

### How It Works

1. **Configs**: All `.lua` files in `Weapons/Configs/Guns/` are automatically loaded
2. **Actions**: All folders in `Weapons/Actions/Gun/` are automatically registered
3. **Zero Manual Registration**: Just create the files and they'll be discovered on game start

### What Changed

**Before (Manual Registration):**
```lua
-- Had to manually add to Locations.lua:
Gun = gunActionsFolder and {
    BaseGun = gunActionsFolder.BaseGun,
    Revolver = gunActionsFolder.Revolver,
    Shotgun = gunActionsFolder.Shotgun,
    AssaultRifle = gunActionsFolder.AssaultRifle,  -- ← Manual entry
    SniperRifle = gunActionsFolder.SniperRifle,    -- ← Manual entry
} or {},

-- Had to manually add to WeaponConfig/init.lua:
WeaponConfig.Guns = {
    Revolver = require(WeaponConfigsFolder.Guns.Revolver),
    Shotgun = require(WeaponConfigsFolder.Guns.Shotgun),
    AssaultRifle = require(WeaponConfigsFolder.Guns.AssaultRifle),  -- ← Manual entry
    SniperRifle = require(WeaponConfigsFolder.Guns.SniperRifle),    -- ← Manual entry
}
```

**After (Auto-Discovery):**
```lua
-- Locations.lua automatically scans Gun actions folder:
Gun = LoadActionCategory(gunActionsFolder),

-- WeaponConfig/init.lua automatically scans Guns folder:
WeaponConfig.Guns = LoadWeaponCategory(WeaponConfigsFolder:FindFirstChild("Guns"))
```

## Creating a New Gun

### Method 1: Using CreateGun.lua (Recommended)

If you have Lua installed on your system:

```bash
lua Tools/CreateGun.lua GunName
```

Example:
```bash
lua Tools/CreateGun.lua AssaultRifle
```

This will automatically create:
- Config file: `Weapons/Configs/Guns/AssaultRifle.lua`
- Actions folder: `Weapons/Actions/Gun/AssaultRifle/`
  - `init.lua` - Main weapon module
  - `Attack.lua` - Firing logic
  - `Equip.lua` - Equip action
  - `Unequip.lua` - Unequip action
  - `Reload.lua` - Reload logic
  - `Inspect.lua` - Inspect action

### Method 2: Manual Creation

If you don't have Lua installed, manually create the files:

1. **Create config file**: `Weapons/Configs/Guns/YourGun.lua`
   - Copy from `Revolver.lua` or `AssaultRifle.lua`
   - Update all weapon stats

2. **Create actions folder**: `Weapons/Actions/Gun/YourGun/`

3. **Create 6 action files**: Copy from an existing gun and replace the name
   - `init.lua`
   - `Attack.lua`
   - `Equip.lua`
   - `Unequip.lua`
   - `Reload.lua`
   - `Inspect.lua`

4. **That's it!** The gun will be auto-discovered on next game start

### Quick Copy Method

```bash
# Copy an existing gun folder
cp -r "d:\MovieeProj\src\ReplicatedStorage\Weapons\Actions\Gun\Revolver" "d:\MovieeProj\src\ReplicatedStorage\Weapons\Actions\Gun\NewGun"

# Copy config
cp "d:\MovieeProj\src\ReplicatedStorage\Weapons\Configs\Guns\Revolver.lua" "d:\MovieeProj\src\ReplicatedStorage\Weapons\Configs\Guns\NewGun.lua"

# Replace all "Revolver" with "NewGun" in the files
sed -i 's/Revolver/NewGun/g' "d:\MovieeProj\src\ReplicatedStorage\Weapons\Actions\Gun\NewGun"/*.lua
sed -i 's/Revolver/NewGun/g' "d:\MovieeProj\src\ReplicatedStorage\Weapons\Configs\Guns\NewGun.lua"
```

## Gun Config Structure

All guns follow this configuration structure:

```lua
local GunConfig = {}

GunConfig.WeaponInfo = {
    Name = "GunName",
    Type = "Gun",
    DisplayName = "Display Name",
    Description = "Gun description",
}

GunConfig.Damage = {
    BodyDamage = 30,
    HeadshotDamage = 60,
    -- Optional damage falloff:
    MinRange = 0,
    MaxRange = 500,
    MinDamageMultiplier = 0.5,
}

GunConfig.Ammo = {
    MagSize = 30,
    DefaultReserveAmmo = 90,
    MaxReserveAmmo = 150,
    ReloadTime = 2.0,
    CanInterruptReload = false,
    AutoReload = true,
}

GunConfig.FireRate = {
    ShotsPerSecond = 10,
    FireMode = "Auto", -- "Semi", "Auto", or "Burst"
    BurstCount = 3,
    BurstDelay = 0.1,
}

GunConfig.Accuracy = {
    HipFireSpread = 2.0,
    ADSSpread = 0.3,
    VerticalRecoil = 5,
    HorizontalRecoil = 2,
    RecoilRecovery = 10,
}

-- Optional: For shotgun-style weapons
-- GunConfig.Shotgun = {
--     PelletCount = 8,
--     PelletSpread = 5,
-- }

return GunConfig
```

## Benefits of Auto-Discovery

✅ **No Manual Registration** - Just create files, they're automatically discovered
✅ **Less Error-Prone** - No forgetting to add entries to multiple files
✅ **Faster Development** - Create guns in seconds, not minutes
✅ **Cleaner Code** - No hardcoded gun lists to maintain
✅ **Scalable** - Add 100 guns without touching Locations.lua or WeaponConfig

## Existing Guns

The following guns are currently available:
- **Revolver** - Classic six-shooter with high damage
- **Shotgun** - Spread-fire weapon with multiple pellets
- **AssaultRifle** - Fully automatic rifle with moderate damage
- **SniperRifle** - High-precision weapon with extreme damage

All guns are automatically discovered and loaded on game start!
