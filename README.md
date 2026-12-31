# Pro Driving - One hand steering (GTA VI — VISE)

**Version:** 1.0.0  
**Target Build:** GTA VI 1.0.2.1  
**Requirement:** VISE (VI Script Extender) 1.2.2+ with `vise-luau` enabled

Drive like a local in Leonida — **100% native one-handed / relaxed driving animations**, with your left arm resting naturally on the door/window sill as soon as you enter a vehicle, **in both First-Person and Third-Person cameras**, and **even in the rain**.

## Features
- **100% Native Animations Only:** Uses GTA VI's built-in `CInVehicleBaseVariationUpdater` (`elbow_rest_arm_in` & `elbow_rest_arm_out`) via the native Ped Blackboard — zero scripted anim overlays, zero bone masks, and zero arm-twisting when turning the steering wheel.
- **Instant & Long-Lasting:** Activates immediately when entering a vehicle as the driver (no two-handed waiting period) and holds continuously, smoothly alternating between relaxed window-arm variations every 3.5–5.5 minutes.
- **First-Person Camera Support:** Unlocks the engine's First-Person restrictions so the window-arm relaxed pose plays seamlessly in both First-Person and Third-Person views (without affecting on-foot First-Person camera or aiming).
- **Rain Restriction Removed:** Removes the vanilla weather gate that forced the character back to two hands whenever it rained.
- **Broad Vehicle Support:** Works across cars, SUVs, pickups, vans, trucks, and eligible four-wheeled vehicles (automatically excludes motorcycles, bicycles, boats, helicopters, planes, and trains).
- **Held Items & Combat Preserved:** Cigarettes, cigars, joints, vapes, drinks, food, mobile phone, drive-by aiming, shooting, and reversing remain 100% native (fully compatible with **Infinite Cigarette & Hands-Free Mouth**).
- **Zero UI & Lightweight:** Runs silently in the background with no menus, HUD clutter, or frame-time overhead. The `.asi` only applies 3 tiny byte patches at startup (no hooks, no per-frame C++ loop), and the `.luau` script supports real-time hot-reload.

## Installation

Extract both folders from `pro-driving-v1.0.zip` into your VISE runner directory:
- `plugins/relaxed_driving.asi` → `<runner_dir>/plugins/relaxed_driving.asi`
- `scripts/relaxed_driving.luau` → `<runner_dir>/scripts/relaxed_driving.luau`

| Launcher / Runner | Compatible? | Where to Install | Notes |
| :--- | :---: | :--- | :--- |
| **Vodka** | Yes | `<vodka_dir>\plugins\` & `<vodka_dir>\scripts\` | Manage VISE under **Mods → VISE**. Keep `enable_luau_watch = true` in `vise.ini` for hot-reload. |
| **Vodka Continued** | Yes | `<vodka_dir>\plugins\` & `<vodka_dir>\scripts\` | Same VISE layout as Vodka. |
| **AmericasLauncher** | Yes | `<selected_runner>\plugins\` & `<selected_runner>\scripts\` | Works across any runner managed by AmericasLauncher with VISE installed. |
| **larp-more-better (LMB)** | Yes | `<runner_dir>\plugins\` & `<runner_dir>\scripts\` | Requires VISE installed in the runner folder. |
| **VIctory-Bogdy** | Yes | `<runner_dir>\plugins\` & `<runner_dir>\scripts\` | Disable bundled **Bogdy Menu** in the launcher's Mods tab so VISE's `ViceHook.dll` bridge does not conflict. |
| **Suspect / Larpcity / Tequila** | Yes | `<runner_dir>\plugins\` & `<runner_dir>\scripts\` | Requires VISE (`vise_core.dll` + `plugins/vise-luau.asi`) in the runner folder. |

## Technical Notes
- **`relaxed_driving.asi` (v3.1.0):** Applies 3 verified 6-byte patches for GTA VI build `1.0.2.1` (and cleanly restores them on shutdown):
  1. `RVA 0x00564311` (`CanPlayInVehicleIdles`) — removes the weather/rain breakout check.
  2. `RVA 0x046CE813` — removes the First-Person camera check in the elbow-rest controller.
  3. `RVA 0x042D4840` — prevents the in-vehicle MoVE updater from clearing active base variations in First-Person mode.
- **`relaxed_driving.luau` (v3.4.0):** Requests native in-vehicle base variations (`0x2844980D` / `0x351D4DB8`) via `PED::_SET_PED_BLACKBOARD_HASH` (`0x8429818C`).

## Changelog

### v1.0.0
- Initial release of **Pro Driving - One hand steering** with native one-handed / arm-on-window driving, First-Person unlock, rain restriction removal, broad vehicle support, zero UI, and full compatibility with held items and Infinite Cigarette.
