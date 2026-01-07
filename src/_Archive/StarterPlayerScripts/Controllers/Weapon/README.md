# Weapon Controllers

## 📦 Drag & Drop Ready

All weapon-related controllers are grouped together in this folder.

## Controllers

- **WeaponController.lua** - Weapon handling, shooting, reloading
- **ViewmodelController.lua** - First-person viewmodel (weapon in hand)
- **InventoryController.lua** - Weapon switching, loadout management

## Usage

All controllers are loaded automatically by `Initializer.client.lua`.

## Dependencies

- Controllers use `Locations` for module paths
- Controllers use `RemoteEvents` for networking
- Controllers use `Config` for settings

