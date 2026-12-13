# Spawning, navigation, and gamepad audit — 5 November 2026

Audited local commit `2917859` using Godot 4.7.2. Spawning admission and gamepad integration passed the focused checks. Ground navigation had reproducible faults; the shared controller now includes the fixes below. Changes are local and have not been pushed.

## Confirmed issues fixed

All changes to gameplay are in `src/enemies/base_enemy.gd`.

1. **Recovery drove forward.** The reverse phase used chassis forward (`-Z`). It now uses the rear (`+Z`). Measured motion checks cover all seven active ground vehicles at different headings.
2. **Navigation creep was discarded.** Normalizing the requested heading removed the `0.35` speed factor returned for engagement creep. The shared steering method now preserves its magnitude when calculating drive speed. A 20 m/s request with a 0.35 command settles at 7 m/s.
3. **Stop commands continued driving.** A zero heading selected current velocity and imposed a minimum drive speed. It now enters the braking branch. Protected-entry tests start each vehicle moving toward the player and verify it stops with more than 18 m separation from a 22 m starting distance.
4. **Replanning could aim behind the vehicle.** A nearby road node already passed along the first route segment could become the new steering target. The controller now checks progress along that segment before selecting its first waypoint.
5. **The central helipad blocked ground pursuit.** Its 40 cm collision edge crosses the road network, below the existing 1.2 m navigation rays. Vehicles could circle outside it indefinitely. The controller now traverses supported steps up to 55 cm, checking upward clearance, forward hull clearance, and a flat landing surface. The actual movement still uses collision resolution. Tests verify traversal of a 40 cm platform and rejection of a 4 m wall for every ground role.

Updated the director test's obsolete five-vehicle expectation to the required seven-vehicle roster. No ground roles or placeholder drones were enabled, and wheel assets, XP progression, and gamepad bindings were not changed.

## Verified behavior

**Spawning:** current and legacy roster filters, disabled public-spawn rejection, unlock gates, population reservations, exact refunds, pause-aware budgets, deterministic selection, and the Titan's explicit launch-bay escorts. All seven ground roles spawn on road corridors in the generated town.

**Navigation:** street graph routes, obstacle responses, recovery, low steps, and all nine regular air roles' approach/facing/reacquisition. The new live ground fixture uses the production town, colliders, and normal enemy physics callbacks. Each vehicle gets 20 simulated seconds to approach from `(76, 76)`, followed by 15 seconds to reacquire a player relocated 76 m west. All seven reach their engagement band in both phases and stay above the ground collision surface.

**Gamepad:** radial deadzones, full-circle camera-relative flight, analog speed, speed caps on all three aircraft, release braking, reversal, independent aim/auto-lock, mouse handoff, multiple devices, disconnect/reconnect, dash direction, rumble requests, settings persistence, menus, real weapons/salvos, upgrades, pause, extraction, and debrief. The full menu/combat flow also passed with rendering enabled.

## Test results

594 checks passed across these 16 current suites. Repeated headless/rendered runs are counted once.

| Suite | Passed |
| --- | ---: |
| Regular wave roster and carrier escorts | 39 |
| Director regressions | 46 |
| Autonomous encounter director | 48 |
| Real city ground spawning | 51 |
| Urban pathfinder | 1 |
| Ground navigation commands — new | 49 |
| Live town ground pursuit — new | 21 |
| Ground unstick and wedging | 4 |
| Obstacle navigation stress | 4 |
| Enemy wall avoidance | 4 |
| Air pursuit and facing | 79 |
| Seven ground vehicle rigs — rendered | 64 |
| 360-degree gamepad movement | 56 |
| Controller handling and aiming | 21 |
| Full controller/menu/combat flow | 71 |
| Presentation and input completion | 36 |

Logs are saved locally in the ignored `artifacts/spawning-navigation-controller-audit-2026-11-05/` directory. The pre-fix steering reproduction records 0/28 passing; the final expanded regression suite records 49/49.

The final editor import exited successfully with no script or import errors. It still reports duplicate asset UIDs between the APC source folder and its `backup_original` copies. `git diff --check` passed.

## Limits and legacy test failures

- The runner reported no connected hardware gamepad. Tests inject actual Godot joypad events, including nonzero device IDs; physical stick feel, device drivers, and motor vibration still require a hands-on check.
- The live ground fixture stages one enemy at a time in the town. This is not an exhaustive assessment of every crowd density, district seed, biome, or full-run balance, and it is not an FPS benchmark.
- The older `test_encounter_loop_verification.gd` remains incompatible with current production APIs and reports 6/10. It constructs disabled ground types through the internal factory, accesses a removed `turret_node` property on the fallback aircraft, omits the floor needed by safe-placement checks, and requests attack slots without establishing active combat. These failures are preserved in the audit logs and are not counted as passing coverage.
- Some older suites report ObjectDB instances retained at exit. The headless showroom's screenshot attempt also produced a dummy-renderer texture error; its rendered rerun passed all 64 checks. These are separate from the navigation corrections.

## Reproduce the new checks

Use a disposable save directory so tests do not overwrite a pilot profile:

```powershell
$env:ZIVA_TEST_DATA_DIR = Join-Path $env:TEMP 'ziva-navigation-check'
& 'D:\Godot\Godot.exe' --headless --path . --script tests/test_ground_navigation_commands.gd
& 'D:\Godot\Godot.exe' --headless --path . --script tests/test_live_ground_pursuit.gd
```

The town pursuit test also accepts `-- --role=scout_buggy --trace` to record one role's route, collision, and recovery state.
