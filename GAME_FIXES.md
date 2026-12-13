# GAME_FIXES.md — Audit & Production Roadmap (Browser & Desktop)

> **Status, 13 December 2026:** Core fixes implemented and local release builds generated. The audit below records the original findings. Release checks and remaining acceptance targets are listed at the end.
> **Target Platforms:** Web Browser (HTML5 / WebAssembly / WebGL2) & Desktop (Windows / macOS / Linux).
> **Assumptions & Project Invariants (`AGENTS.md`):**
> - Preserve `XpManager` (`src/player/xp_manager.gd`) + `LevelUpUi` (`scenes/ui/level_up_ui.tscn`) as the sole authoritative physical-pickup XP and upgrade draft pipeline; never award XP directly on kill and do not re-enable `RunProgression`'s legacy auto-draft loop.
> - Preserve the 7 active ground vehicles (`scout_buggy`, `assault_apc`, `rail_crawler`, `siege_tank`, `gatling_heavy`, `raptor_raider`, `desert_barrage_rover`), universal shared wheel resource (`universal_wheel_mesh.res`), and keep the 8 disabled ground types + 5 placeholder regular-wave drones excluded from public wave spawning.
> - Browser deployment targets standard static hosts (itch.io, GitHub Pages, CrazyGames, Poki) using **Single-Threaded Web Export** (no mandatory `SharedArrayBuffer` / COOP+COEP header lock-in).

---

## 1. Overview

- **Tech Stack:** Godot Engine `4.8.stable` (`gl_compatibility` / OpenGL ES 3.0 / WebGL 2.0), GDScript, Jolt Physics 3D (Desktop), procedural & `.glb`/`.res` 3D assets, procedural 16-bit PCM `AudioStreamWAV` synthesizer with optional WAV overrides.
- **Entry Point:** `project.godot` → `run/main_scene="res://scenes/ui/main_menu.tscn"` (`src/ui/menus/main_menu.gd`) backed by 11 Autoload singletons (`EventBus`, `GameManager`, `InputManager`, `CombatDirector`, `ProfileManager`, `AudioManager`, `FXManager`, `ShaderManager`, `SettingsStore`, `UIFlow`, `XpManager`).

### File Map (10 lines)
```text
project.godot / export_presets.cfg   # Engine config, display stretch, physics, export targets
autoload/*.gd                        # 9 global singletons (state, director, input, audio, profile, settings, UI flow)
data/{aircraft_specs,game_constants}.gd # Authoritative aircraft stats, weapon tables, economy & boundary constants
scenes/main_game.{tscn,gd}           # Master gameplay orchestrator (world, player, spawners, HUD, modals)
scenes/ui/*.tscn & src/ui/menus/*.gd # MainMenu, VehicleSelectionMenu, HangarMenu, SettingsMenu, PauseMenu, Debrief, Loading
src/ui/*.gd                          # CombatHUD, SurvivalHUD, TacticalRadar, LevelUpUi, BossDecisionDialog, trackers
src/player/*.gd                      # 3D helicopter flight physics, chin turret, 4 weapons, salvo, countermeasures, XP
src/enemies/** & src/installations/* # EnemySpawner, BaseEnemy AI, 7 ground rigs, air gunships, Wave 10 Bosses, SAM/Radar
src/combat/*.gd & src/loot/*.gd      # Swept raycast/splash Projectiles, DamageReceiver, LootManager, Coins & XpDrops
src/world/*.gd & src/effects/*.gd    # Procedural CityGenerator, DestructibleBuilding, UrbanPathfinder, pooled FXManager
```

### Core Game Loop Today
1. **Boot & Front-End:** Autoloads initialize settings (`user://heli_town_settings.json`), profile (`user://heli_town_profile.json`), input bindings, and procedural audio streams, then load `MainMenu`.
2. **Pre-Sortie Setup:** Player opens `HangarMenu` to spend banked credits on permanent Systems/Perks/Weapon Mods, or clicks **Select Airframe** → `VehicleSelectionMenu` (Apache, Nighthawk, Warlock + Biome selector) → **Deploy**.
3. **Streaming & World Prep:** `UIFlow.load_destination()` spawns `LoadingScreen`, streams `scenes/main_game.tscn`, awaits `CityGenerator` (16×16 procedural destructible city blocks + road pathfinding graph), applies permanent loadout, and starts Wave 1.
4. **Active Sortie:** Player flies a 3D helicopter managing Hull, Fuel, Flares, Chin-Turret Weapons (MG, Hellfire, Hydra Rockets, Flak Shotgun), Painted Salvo, and Devastation Super while `CombatDirector` spends fast/slow credit streams across Waves 1–10 alongside side Tactical Missions and Cargo deliveries.
5. **Progression & Climax:** Physical XP gems collected by `MagnetSensor` trigger `XpManager` → `LevelUpUi` 3-card rarity drafts; Wave 10 spawns a Flagship Boss whose defeat opens `BossDecisionDialog` (**Secure Extraction** vs **Endless Overdrive Wave 11+**); death or extraction settles payouts via `GameManager.settle_extraction()` → `ProfileManager.record_run()` → `DebriefScreen`.

---

## 2. Blockers (P0)

Anything below crashes, fails to load/export, corrupts assets/UI, or makes Browser & Desktop builds unplayable:

1. **3.55 GB Unfiltered Export Footprint Crashes Browser Wasm & Breaks Windows Embedded `.exe`**
   - **Location:** `export_presets.cfg:8-10, 21` (`export_filter="all_resources"`, `exclude_filter=""`, `binary_format/embed_pck=true`) + `assets/` (`2,055.87 MB`) + `addons/` (`1,494.68 MB`).
   - **Cause:** Only 109 files (`458.76 MB` uncompressed) in `assets/` are referenced at runtime. The export currently bundles `1.49 GB` of `addons/` binaries (`.so`, `.exe`, `.pak`), `187 MB` of `.blend` sources, `259 MB` of `*backup*` duplicates, unused `.glb` assemblies, and `tests/`/`artifacts/`. WebAssembly (`wasm32`) has a hard 2 GB memory ceiling and cannot download or mount a multi-GB `.pck`; Windows PE executables also break above 2 GB when `embed_pck=true`.
   - **Fix:** Add explicit `exclude_filter="addons/*, tests/*, tools/*, docs/*, artifacts/*, *.blend, *.blend1, *backup*, *_assembled.glb"`, set `embed_pck=false` (or keep `.pck` < 60 MB after stripping unused assets & compressing textures), and move/ignore non-runtime source backups.

2. **144 MB Embedded Raw Textures Inside Four `.res` Mesh Files Cause Massive Load Stalls & WebGL OOM**
   - **Location:** `assets/Enemy/tank_game_ready/universal_wheel_mesh.res` (`36.04 MB`), `tank_hull_mesh.res` (`36.09 MB`), `tank_turret_base_mesh.res` (`36.03 MB`), `tank_turret_gun_mesh.res` (`36.01 MB`), preloaded via `src/enemies/raider_visuals.gd:5-21`.
   - **Cause:** Unlike the other tank `.res` meshes (`0.02–0.39 MB`), each of these four `.res` files embeds its own uncompressed multi-megabyte PBR `ImageTexture` payloads directly inside the binary mesh resource, consuming >500 MB of RAM/VRAM when `RaiderVisuals` preloads all 16 enemy scenes simultaneously.
   - **Fix:** Strip embedded `StandardMaterial3D`/raw `Image` data from those 4 `.res` meshes so they reference a single shared, VRAM-compressed external material/texture (reducing `144 MB` → `< 4 MB`), and lazy-load/prewarm enemy rigs by wave gate instead of synchronous `const preload()` of all 16 scenes on boot.

3. **Primary UI Pixel Font Fails to Load in All Exported Builds (Browser & Desktop `.pck`)**
   - **Location:** `src/effects/floating_text.gd:19-30` (`FloatingText.get_pixel_font()`).
   - **Cause:** Uses `FileAccess.file_exists("res://src/effects/press_start_2p.ttf")` and `FileAccess.get_file_as_bytes(...)`. On export, Godot converts `.ttf` into `.godot/imported/*.fontdata` and strips the raw `.ttf` file from `res://`, so `file_exists()` returns `false`. It then falls back to `SystemFont(["Impact", "Arial Black"])`, which does not exist in the Browser Wasm sandbox and breaks all pixel UI metrics on Desktop.
   - **Fix:** Load the imported font resource via `preload("res://src/effects/press_start_2p.ttf")` (or `ResourceLoader.load()`), which resolves cleanly via Godot's `.import` remap table in Editor, Desktop, and Web.

4. **Audio Sample Overrides Fail in Exported `.pck` / Web Builds via `ProjectSettings.globalize_path()`**
   - **Location:** `autoload/audio_manager.gd:209-211` (`_load_sample_overrides()`).
   - **Cause:** Calls `FileAccess.file_exists(path)` followed by `AudioStreamWAV.load_from_file(ProjectSettings.globalize_path(path))`. `globalize_path("res://...")` cannot resolve files packed inside a `.pck` or WebAssembly virtual filesystem, throwing runtime errors and failing to load any `.wav` overrides.
   - **Fix:** Replace with `if ResourceLoader.exists(path): var sample := ResourceLoader.load(path) as AudioStreamWAV` (duplicating only if mutating loop points).

5. **Missing Web (HTML5) Export Preset, Browser Audio Autoplay Unlock, and Jolt Web Physics Fallback**
   - **Location:** `export_presets.cfg:1-36`, `project.godot:53` (`3d/physics_engine="Jolt Physics"`), `autoload/audio_manager.gd:36-38, 107-112`.
   - **Cause:**
     1. `export_presets.cfg` has no `Web` preset (`VRAM/ETC2` textures, Wasm single-threaded export, custom HTML loading shell).
     2. `project.godot` forces `"Jolt Physics"` globally without a `.web` override (`3d/physics_engine.web="GodotPhysics3D"`), risking Wasm physics initialization failure on single-threaded browser hosts.
     3. `AudioManager._ready()` starts BGM playback before any user gesture; browsers block WebAudio autoplay until the first click/keypress/tap, leaving music muted or stems out of phase.
   - **Fix:** Add a configured `Web` preset (`variant/thread_support=false`, `vram_texture_compression/for_mobile=true`), add `3d/physics_engine.web="GodotPhysics3D"` in `project.godot`, and gate/resync WebAudio BGM playback on the first input gesture.

6. **Quit Actions & Desktop Window Manipulation Lock Up or Misbehave in Browser**
   - **Location:** `autoload/ui_flow.gd:21-30` (`quit_game()`), `src/ui/menus/main_menu.gd:15, 155-156`, `src/ui/menus/pause_menu.gd:13, 274-275`, `autoload/settings_store.gd:100-136` (`_apply_window()`, `preview_display()`).
   - **Cause:** `get_tree().quit()` on Web freezes the Wasm canvas on a dead frame with no recovery. `SettingsStore._ready()` calls `DisplayServer.window_set_size(1280, 720)` and `window_set_position(...)`, and `SettingsMenu` shows `"Borderless desktop"` + a 10-second native `ConfirmationDialog` revert timer that loses browser user-gesture fullscreen permission.
   - **Fix:** Hide `Exit`/`Quit` buttons when `OS.has_feature("web")`; guard desktop window sizing/positioning behind `not OS.has_feature("web")`; replace Web display mode with a direct user-gesture Fullscreen toggle (`F11` / button).

7. **Synchronous 23.7 MB `player.tscn` Instantiation Inside `LoadingScreen._init()` Freezes UI Before Transition**
   - **Location:** `autoload/ui_flow.gd:70-71` + `src/ui/menus/loading_screen.gd:95-98, 639-656`.
   - **Cause:** `LoadingScreen._init()` calls `_build_ui()` → `_setup_preview()` *before* `UIFlow` adds `loader` to the SceneTree (`is_inside_tree()` is always `false`). Reuse of `selection.heli_model` at line 639 always fails and falls back to `load("res://scenes/player/player.tscn").instantiate()`, freezing the main thread on click before the loading curtain even draws. Also `RenderingServer.force_draw(false)` at `src/ui/menus/loading_screen.gd:292` risks WebGL frame re-entrancy glitches on Web.
   - **Fix:** Move `_build_ui()` from `_init()` to `_ready()` (after `add_child(loader)`), so `VehicleSelectionMenu.heli_model.duplicate()` succeeds instantaneously without reloading `player.tscn`, and skip `RenderingServer.force_draw(false)` when `OS.has_feature("web")`.

---

## 3. Game Flow

Audit of **Boot → Main Menu → Play → Pause → Game Over → Restart / Quit**:

| Stage | Current Behavior | What Is Broken or Missing |
| :--- | :--- | :--- |
| **Boot** | Loads 11 autoloads synchronously → opens `scenes/ui/main_menu.tscn`. | `AudioManager._generate_procedural_sounds()` (`autoload/audio_manager.gd:37`) synthesizes ~30 WAV buffers + 3 full BGM tracks synchronously in GDScript on boot, causing a noticeable startup stall (especially in Browser Wasm). Application title in `project.godot:13` has a typo: `"ZIVA HELI TOWN HELLL"`. |
| **Main Menu → Play** | **Select Airframe** opens `VehicleSelectionMenu` → select aircraft & biome → **Deploy** → `LoadingScreen` → `MainGame`. | **Difficulty selection** (`Casual` / `Normal` / `Hard`) exists in `CombatDirector` (`autoload/combat_director.gd:45`) and `BaseEnemy`, but is missing from the pre-sortie flow. **Flight Academy / Tutorial** (`scenes/tutorial/flight_academy.tscn`) exists in the repo, yet `MainMenu` (`src/ui/menus/main_menu.gd:70, 243`) forcefully hides `AcademyBtn`, leaving zero interactive onboarding. |
| **Play → Pause** | `Esc` / `P` / `Start` toggles `PauseMenu` (`GameManager.RunState.PAUSED`, `get_tree().paused = true`). | **Mid-death pause bug:** `PlayerHelicopter` has a ~2.4s crash spiral (`is_dying = true` in `src/player/player_helicopter.gd:1393`) while `GameManager.current_state` remains `ACTIVE`. Pressing `Esc` during the crash spiral opens `PauseMenu` at `0% Hull` before death settles (`src/ui/menus/pause_menu.gd:190`). Also, browser tab blur / visibility loss does not auto-pause active combat (`autoload/input_manager.gd:316` clears sticks on focus loss, but `GameManager` keeps enemies shooting the player!). |
| **Play → Level Up / Boss Decision** | XP gem collection triggers `LevelUpUi`; Wave 10 Boss kill triggers `BossDecisionDialog`. | Legacy `UpgradeDialog` (`src/ui/upgrade_dialog.gd`) is still instantiated inside `scenes/main_game.tscn:11` and connected in `scenes/main_game.gd:49-51`. Should remain inert/disconnected so only `LevelUpUi` can ever present drafts. |
| **Play → Game Over / Victory** | Death or Wave 10 extraction calls `GameManager.settle_extraction()` → `ProfileManager.record_run()` → `DebriefScreen.show_debrief()`. | `DebriefScreen` (`src/ui/menus/debrief_screen.gd:125-130`) hides `breakdown_label` completely — **player never sees why they died** (`cause_of_death`: Fuel Starvation vs SAM vs Collision) **nor their credit/salvage payout breakdown**. |
| **Restart / Quit** | `DebriefScreen` has **PLAY AGAIN** and **QUIT**. `PauseMenu` has **Restart**, **Main Menu**, **Quit**. | **Broken "PLAY AGAIN" UX:** `DebriefScreen._on_retry_pressed()` (`src/ui/menus/debrief_screen.gd:279-280`) does **not** restart the sortie — it exits to `MainMenu` and reopens `VehicleSelectionMenu`. **Misleading "QUIT" label:** `DebriefScreen` labels its Main Menu button `"QUIT"` (`line 108`). Native `ConfirmationDialog` popups (`autoload/ui_flow.gd:151`) are completely unstyled raw OS/Godot gray windows. |

---

## 4. Menus

### Main Menu (`scenes/ui/main_menu.tscn`, `src/ui/menus/main_menu.gd`)
- **Exists:** Pixel hangar backdrop (`assets/ui/pixel_hangar_menu.png`), wallet bar (`Credits`, `Salvage`, `High Score`), buttons for `Select Airframe`, `Hangar & Armory`, `Pilot Settings`, `Flight Manual`, `Exit`.
- **Missing / Broken:**
  - Hardcoded pixel button box (`box.position = Vector2(88, 177)` at `line 221`) breaks alignment whenever viewport resolution differs from `1280×720`.
  - Title header is wiped blank (`$TopBar/TitleLabel.text = ""` at `line 210`), relying solely on baked text in the background PNG (which crops under `STRETCH_KEEP_ASPECT_COVERED` on non-16:9 screens).
  - `AcademyBtn` (Flight Tutorial) is hidden (`line 70`); `ExitBtn` is visible on Browser where quitting hangs the canvas; `FlightManualDialog` (`line 143`) uses an unstyled default `AcceptDialog` (`900×540`) that overflows small viewports.
- **To Add:** Proper container-anchored layout, styled in-theme Flight Manual modal (or re-enabled Flight Academy tutorial option), Browser-aware Exit visibility, and Quick Mute toggle icon for web convenience.

### Vehicle Selection & Hangar Menus (`src/ui/menus/vehicle_selection_menu.gd`, `src/ui/menus/hangar_menu.gd`)
- **Exists:** 3D interactive turntable showroom (`Apache`, `Nighthawk`, `Warlock`), truthful stat bars, Biome selector (`Town`, `Desert`, `Harbor`), 4-tab `HangarMenu` (8 Systems, 8 Perks, 4 Weapon Mods, Career Dossier).
- **Missing / Broken:**
  - **Difficulty selector** (`Casual` / `Normal` / `Hard`) missing next to Biome selector in `VehicleSelectionMenu`.
  - `HangarMenu` (`line 226`) sets **no `Theme`**, inheriting mismatched oversized button plates from `MainMenu`; Perks tab (`line 521`) forgets `btn.disabled = not pm.can_afford(cost)` (inconsistent with Systems tab `line 427`); hardcoded 2-column `GridContainer` (`lines 363, 460`) clips text on narrow viewports.

### Settings Menu (`src/ui/menus/settings_menu.gd`, `autoload/settings_store.gd`)
- **Exists:** Display mode, FPS cap, VSync, Master/SFX/Music sliders, Camera shake, Reduce flashes, Show FPS telemetry, HUD scale (`1.0x–1.25x`), Controller deadzones/sensitivity/invert/rumble, read-only control bindings list, Restore defaults.
- **Missing / Broken:**
  - `MenuTheme` (`src/ui/menus/menu_theme.gd`) fails to style `HSlider`, `ScrollContainer`, `PanelContainer`, and `Tab` states — sliders and checkboxes look like raw Godot default gray debug widgets.
  - `SettingsStore.DEFAULTS` (`autoload/settings_store.gd:5`) enables `"telemetry": true` (FPS counter ON by default) and `"vsync": false` (screen tearing ON by default on Desktop!).
  - No **Mouse Sensitivity / Graphics Quality (Outlines / Shadow quality)** options for low-end laptops & browsers; Web display options show unsupported `"Borderless desktop"` and unstyled `ConfirmationDialog`.
- **To Add:** Styled custom theme for sliders/toggles/tabs, VSync ON by default (`vsync_mode=1`), Telemetry OFF by default, Graphics Quality toggle (Outlines/Shadows for Web performance), and clean one-click Fullscreen toggle.

### Pause Menu (`src/ui/menus/pause_menu.gd`)
- **Exists:** Live mission telemetry card, Resume, Restart, Settings, Main Menu, Quit, plus editor-only shader debug toggles.
- **Missing / Broken:** Uses system sans-serif `MenuTheme` instead of unified tactical typography; `UIFlow.confirm_action` spawns unstyled gray `ConfirmationDialog`; can be opened during player death spiral; hides Quit button check missing on Web.
- **To Add:** Unified tactical card theme, in-canvas styled confirmation modal (`ConfirmModal`), auto-pause on browser tab/window focus loss, and Web-safe button list.

### Game Over / Victory (`DebriefScreen`, `src/ui/menus/debrief_screen.gd`)
- **Exists:** Outcome title (`VICTORY` / `GAME OVER`), Sortie Score, High Score, `NEW HIGH SCORE` badge, single-line summary (`TIME / KILLS / COINS / WAVE`), `PLAY AGAIN` and `QUIT` buttons.
- **Missing / Broken:**
  - **Cause of death** (`"Fuel Starvation"`, `"SAM Missile"`, etc.) and **Financial Payout Breakdown** (`Banked Pay`, `At-Risk Recovered/Lost`, `Salvage Converted/Lost`, `Net Credits Added`) are computed and hidden (`line 130`).
  - `PLAY AGAIN` kicks back to menu instead of restarting immediately; `QUIT` goes to Main Menu (misleading label) and its hover style flashes bright red over dark brown (`line 110`).
- **To Add:** Visible Cause-of-Death subtitle, clean 2-column Payout & Stats summary card, animated credit count-up tween, and 3 clear actions: **DEPLOY AGAIN** (instant restart with current loadout), **HANGAR & UPGRADES** (jump straight to Hangar), and **MAIN MENU**.

---

## 5. Gameplay

- **Controls (`autoload/input_manager.gd`, `src/player/player_helicopter.gd`):**
  - Twin-stick / KB+M flight (WASD/Arrows thrust+yaw, Q/E strafe, Space/Shift climb, Ctrl/C/Z descend, Alt/X dash, LMB fire, RMB paint salvo, 1–4/Wheel weapon switch, F flares, R reload, V/G super, T mission, M radar zoom).
  - *Bugs:*
    1. `Climb` binds both `Space` (`input_manager.gd:65`) and `Shift`, while `LoadingScreen` tip (`src/ui/menus/loading_screen.gd:64`) tells players `"evasive barrel rolls [SPACE / RB]"` and tip `line 60` says `"flares [F / B]"` when `B` on gamepad is actually `evasive_dash` (`input_manager.gd:78`) and `LB` is flares (`line 90`)! **Tutorial/loading tips actively teach wrong controls.**
    2. `F3` and `F6–F10` developer hotkeys (`src/ui/debug_telemetry_overlay.gd:48`, `autoload/shader_manager.gd:415-451`) are active in player builds and hijack browser function keys.
- **Powerups & Player Subsystems (`src/player/player_helicopter.gd:1358-1378`):**
  - *Bug 1 (Broken Overdrive Super Charge):* `activate_overdrive()` (`line 1374`) checks `if has_node("Super"): get_node("Super").add_charge(100.0)`, **but the child node is named `"DevastationSuper"`**! Overdrive pickups fail to charge the Super ability.
  - *Bug 2 (Silent Shield & Overdrive Audio):* `activate_shield()` (`line 1363`) and `activate_overdrive()` (`line 1377`) call `play_sfx("super_activate")`, which does not exist in `AudioManager.sound_cache` (key is `"super"`).
  - *Bug 3 (Frame-Rate Dependent Crash Physics):* `_process_death_sequence()` (`lines 1456-1457`) multiplies `velocity.x *= 0.97` per tick without `delta`.
- **Collisions & Boundaries:**
  - Swept raycast projectiles (`src/combat/projectile.gd:158-166`) with 12m vertical splash cap and building cover raycast occlusion (`lines 220-229`) work solidly. Playable boundary (`GameConstants.BOUNDARY_HARD_RADIUS`) warns and applies hazard damage.
- **Win / Lose Conditions:**
  - *Lose:* Hull reaches `0` (from enemy fire, building collision, boundary hazard, or Fuel Starvation ticking damage when Fuel hits `0%`).
  - *Win:* Survive Waves 1–9 and defeat the Wave 10 Boss → `BossDecisionDialog` offers **Secure Extraction (Victory)** or **Endless Overdrive (Wave 11+)**.
  - *Missing Feedback:* When Fuel drops to `0%`, there is no prominent center-screen `"FUEL DEPLETED — HULL FAILING"` alert banner (only a single alarm chime at 20% and small 10px green/red text).
- **Difficulty (`autoload/combat_director.gd:45, 249-258`):**
  - Backend supports `Casual` (`0.65x` pop, `0.75x` scaling), `Normal` (`1.0x`), and `Hard` (`1.12x` pop, `1.20x` scaling), plus wave themes (`Swarm Tide`, `Armored Column`, `Storm Surge`, `Night Surge`). Missing UI selector in `VehicleSelectionMenu` and persistence in `GameManager`/`ProfileManager`.
- **Scoring, Economy & Save/High Score (`autoload/game_manager.gd`, `autoload/profile_manager.gd`):**
  - *Bug (Dead Persistent Salvage Counter):* `GameManager.settle_extraction()` (`game_manager.gd:288, 297-321`) converts `carried_salvage` into credits (`salvage_credits`) and omits `"salvage"` from `run_summary`. Consequently, `ProfileManager.record_run()` (`profile_manager.gd:95`: `summary.get("salvage", 0)`) **always adds `0`**, so `SALVAGE: 0` displayed on `MainMenu`, `VehicleSelectionMenu`, and `HangarMenu` never increments and has no spend sink! **Fix:** Either bank extracted salvage units into `ProfileManager.salvage` (or remove the redundant persistent `SALVAGE: 0` header counter from menus and display Salvage strictly as an in-run bonus resource that converts `1 Salvage = 5 CR` on extraction).
  - *Save Atomic Write Compatibility (`src/ui/menus/game_storage.gd:21-25`):* `DirAccess.copy_absolute` + `DirAccess.rename_absolute` over an existing file can fail on sandboxed Web `IDBFS` (`user://`); add safe direct write fallback when `rename_absolute` returns an error on Web and flush IndexedDB cleanly.

---

## 6. UI/UX Polish

### Unified Visual Theme (`src/ui/menus/menu_theme.gd`)
- **Current Problem:** Three clashing UI styles coexist:
  1. `MainMenu` uses `Press Start 2P` pixel plates (`#385e66`) with purple shadows (`#241746`) and painted rivets.
  2. `VehicleSelectionMenu`, `LoadingScreen`, `SurvivalHUD`, and `DebriefScreen` use dark tactical aviation slate (`#080f14` / `#10202a`), cyan telemetry (`#00e5ff`), and amber/gold accents (`#ffd275`) with `Press Start 2P`.
  3. `PauseMenu`, `SettingsMenu`, `HangarMenu`, `BossDecisionDialog`, `LevelUpUi`, and native `ConfirmationDialog`s fall back to Godot's default unstyled sans-serif font and raw gray sliders/popups.
- **Target Design System ("Tactical Air Command"):**
  - **Palette:** Deep Cockpit Slate `#080f14` / `#0e1821` (surfaces), Steel Teal `#2c4f5c` (borders), Radar Cyan `#38e2d4` (info/XP/focus), Tactical Amber `#ffd275` (headers/credits/CTA), Alert Crimson `#ef3b3a` (hull/warnings), Emerald `#38d878` (repairs/success), Off-White `#e8f1ee` (body text).
  - **Typography (2 Fonts Max):**
    1. **Display / HUD / Buttons:** `Press Start 2P` (`res://src/effects/press_start_2p.ttf`) at integer multiples (`12px`, `16px`, `24px`, `36px`) for headers, numeric readouts, and primary buttons.
    2. **Body / Descriptions:** Clean readable sans-serif/monospace UI font (`15–18px` at 1080p) for multi-line upgrade card descriptions, Hangar tooltips, and Settings labels so dense text is effortless to read.
  - **Complete Widget Styling in `MenuTheme`:** Style `Button`, `OptionButton`, `CheckBox`, `HSlider` (track, grabber, grabber highlight), `ProgressBar`, `TabContainer`/`TabBar`, `ScrollContainer` scrollbars, `PanelContainer`, and replace raw `ConfirmationDialog`/`AcceptDialog` windows with an in-canvas styled `TacticalModal` overlay.

### HUD Clarity (`src/ui/hud.gd`, `src/ui/survival_hud.gd`)
- Add **4-Weapon Slot Bar** (`[1] MG`, `[2] HELLFIRE`, `[3] HYDRA`, `[4] FLAK`) showing active weapon highlight, ammo/reload progress ring, and scroll/number key badges.
- Display **Active Combo Multiplier (`x1.0` – `x6.0`) with decay bar** and **At-Risk vs Banked Credits** in `SurvivalHUD` so players understand score multipliers and extraction stakes.
- Add pulsing **Low Fuel (`<= 20%`) / Fuel Empty (`0%`)** and **Countermeasure Cooldown** indicators near the reticle/survival cluster.
- Default `FPS Telemetry` overlay to **OFF** (`SettingsStore.DEFAULTS.telemetry = false`) so the top-right corner stays clean around `LVL` and `TacticalRadar`.

### Micro-Interactions, Transitions & Juice
- **Buttons & Cards:** Consistent hover lift/border brighten tween (`100ms`), pressed scale/inset state, focus ring for keyboard/gamepad, and `ui_hover` / `ui_click` SFX wired uniformly across **all** menus (including `LevelUpUi` cards, `BossDecisionDialog`, `SettingsMenu` tabs, and `DebriefScreen`).
- **Transitions:** Smooth `180–250ms` screen fade curtains on *both* Menu → Loading → Gameplay and Pause/Debrief → Restart/Menu; fix `LevelUpUi` first-open pivot (`pivot_offset` computed *after* layout pass via `resized` / deferred sizing so it scales from center, not `(0,0)`).
- **Cheap Gameplay Juice:** Score/Combo pop punch tween on HUD, subtle vignette/bar flash on shield break & reload completion, audio pitch escalation on XP pickup streaks, and animated payout counter on `DebriefScreen`.

---

## 7. Scaling and Responsiveness

### Current Scaling Defect
- `project.godot:39-42` sets `viewport_width=1280`, `viewport_height=720`, `stretch/mode="canvas_items"`, `stretch/aspect="expand"`.
- Simultaneously, `VehicleSelectionMenu._fit_aircraft_layout()` (`line 1158`) and `DebriefScreen._fit_layout()` (`line 172`) manually compute `minf(size.x / 1280.0, size.y / 720.0)` and scale controls in code, while `MainMenu` (`line 221`) hardcodes `Vector2(88, 177)` without scaling, causing misaligned backgrounds and inconsistent UI scale across aspect ratios!

### Standardized Resolution & Letterboxing Fix
1. **Fixed Internal Resolution (`1920×1080`) with Letterboxing (`aspect="keep"`):**
   - Set `project.godot`:
     - `window/size/viewport_width=1920`
     - `window/size/viewport_height=1080`
     - `window/size/window_width_override=1280` & `window_height_override=720` (comfortable default windowed launch size on 1080p laptops)
     - `window/stretch/mode="canvas_items"`
     - `window/stretch/aspect="keep"` (renders clean black letterbox/pillarbox bars with **zero stretching** on 16:10, 21:9 ultrawide, 4:3, and mobile browser viewports)
     - `window/stretch/scale=1.5` (or author native `1920×1080` container layouts and remove redundant manual `1280×720` `_fit_layout()` scale hacks so 2D UI, 3D `Camera3D.unproject_position()` target brackets, and `SubViewport` previews share one exact coordinate space!).
     - `window/dpi/allow_hidpi=true` and `gui/subwindows/embed_subwindows=true` for crisp Retina/HiDPI rendering and Web compatibility.
2. **Aspect Ratio & Resize Matrix to Verify:**
   - `1920×1080` & `1280×720` (`16:9` — zero bars, pixel-crisp).
   - `1920×1200` / MacBook `16:10` (clean top/bottom letterbox bars, no HUD cutoff).
   - `2560×1080` / `3440×1440` (`21:9` ultrawide — clean left/right pillarbox bars, radar & sidebar stay framed, mouse reticle & 3D `unproject_position` stay 1:1 aligned).
   - `960×540` & `800×450` (embedded itch.io iframe / small browser window — legible fonts, scrollable `SettingsMenu` & `HangarMenu`, `LevelUpUi` 3-card row fits with comfortable outer margins).
3. **Global Fullscreen Toggle & Input Parity:**
   - Bind `F11` and `Alt+Enter` globally (plus an in-UI Fullscreen icon button on `MainMenu` / `PauseMenu` for Browser players) to toggle `WINDOW_MODE_FULLSCREEN` ↔ `WINDOW_MODE_WINDOWED`.
   - Maintain seamless hot-switching between **Mouse + Keyboard** and **Gamepad** (`InputManager` radial deadzones, focus restoration on every modal open/close).

---

## 8. Performance

**Targets:** Locked **60 FPS** (`<= 16.6 ms` frame time during Wave 8–10 peak combat on mid-range desktop & WebGL2 browser) | **Initial Web Load `< 4s`** (`< 45 MB` compressed build) | **Sortie Transition `< 1.5s`**.

### Identified Bottlenecks & Concrete Fixes

| Bottleneck | File & Line | Impact | Concrete Fix |
| :--- | :--- | :--- | :--- |
| **1. 3.55 GB repository bloat + 458 MB uncompressed runtime textures/meshes** | `assets/Enemy/tank_game_ready/*.res` (`144 MB`), `assets/Enemy/air/**/*.png` (`3–6 MB` each), `assets/player/player.glb` (`23.7 MB`) | Crashes WebAssembly RAM, 10+ sec load stalls, >1.5 GB VRAM | Strip embedded textures from the 4 `.res` meshes; set texture `.import` `process/size_limit=512` (`1024` for player helicopter) + VRAM compression (`S3TC/BPTC` Desktop, `ETC2/ASTC` Web); exclude unused `.blend`/backups/`addons`. |
| **2. All 16 enemy visual `.tscn` rigs synchronously `preload()`ed at script parse time** | `src/enemies/raider_visuals.gd:5-21` | Massive memory & shader compilation spike entering `MainGame` | Load enemy visual scenes via a lazy/wave-staged registry (warming Wave 1–2 rigs during `LoadingScreen` and streaming later-wave rigs between waves). |
| **3. Unpooled `Projectile` nodes & per-explosion physics shape allocations** | `src/player/player_weapons.gd:8`, `src/combat/projectile.gd:188, 201-202` | High rapid-fire MG + enemy bullet `instantiate()`/`queue_free()` churn; `SphereShape3D.new()` allocated per explosion | Add a bounded **Projectile Pool** (`128` pre-allocated `Projectile` nodes recycled on impact/expiry) and cache static `PhysicsShapeQueryParameters3D` + `SphereShape3D` in `Projectile`. |
| **4. Unpooled `Pickup` & `XpDrop` nodes + runtime mesh/material creation + dead merge code** | `src/loot/loot_manager.gd:73, 91-199` | Calls `load("res://scenes/loot/xp_drop.tscn")` on every kill; creates `SphereShape3D.new()`, `StandardMaterial3D.new()`, and primitive `Mesh.new()` per coin; XP merge check at `line 91` is dead code | Preload & pool `XpDrop` (`64` slots) and `Pickup` (`64` slots); share static meshes, shapes, and materials per `PickupType`; coalesce nearby `XpDrop`s and `COIN`s when active count exceeds 40. |
| **5. `ShaderManager` multi-pass `material_overlay` outlines applied to every coin/pickup** | `src/loot/loot_manager.gd:200-201`, `autoload/shader_manager.gd:272` | Doubles draw calls on dozens of tiny spinning coins & pickups in WebGL2 | Remove `apply_selective_outline` from small pickups/coins (they already use emissive materials) and expose an Outlines toggle in Settings for low-end Web GPUs. |
| **6. Synchronous GDScript PCM audio synthesis on boot** | `autoload/audio_manager.gd:37, 162-196` | Iterates hundreds of thousands of samples in interpreted GDScript during `_ready()`, stalling startup in Browser Wasm | Pre-bake the 3 procedural BGM stems (or generate BGM lazily/chunked after first frame) and keep boot synthesis strictly to lightweight short SFX (`< 150 ms` total boot budget). |
| **7. Per-frame HUD & Audio work when unchanged** | `src/ui/hud.gd:276` (`targeting_overlay.queue_redraw()` every frame), `autoload/audio_manager.gd:43-45` (recomputing `linear_to_db` on 16 players every frame) | Unnecessary CPU/Canvas work at 60 FPS | Redraw `targeting_overlay` only when target/locks move or exist; update SFX `AudioStreamPlayer.volume_db` on play + volume setting change instead of every `_process` tick; add missing `delta` to `player_helicopter.gd:1456-1457`. |
| **8. `LoadingScreen` 4× MSAA SubViewport + synchronous `player.tscn` fallback** | `src/ui/menus/loading_screen.gd:470, 650` | Wastes GPU fillrate & stalls CPU while streaming world | Set `preview_viewport.msaa_3d = Viewport.MSAA_2X` (or `DISABLED` on Web) and move `_build_ui()` to `_ready()` to duplicate existing airframe mesh. |

---

## 9. Platform

### Browser (Web / HTML5 / WebGL2)
- **Export Configuration (`export_presets.cfg`):**
  - Add `[preset.1]` (`platform="Web"`, `export_path="./build/web/index.html"`).
  - Set `variant/thread_support=false` (Single-Threaded Wasm so it runs on **any** static web host — itch.io, GitHub Pages, Netlify, S3 — without requiring `Cross-Origin-Isolation` / `SharedArrayBuffer` headers).
  - Set `vram_texture_compression/for_desktop=true` and `vram_texture_compression/for_mobile=true` (covers both desktop browsers via S3TC/BC and mobile/macOS Safari browsers via ETC2/ASTC).
  - Set `progressive_web_app/enabled=false`, `html/focus_canvas_on_start=true`, `html/experimental_virtual_keyboard=false`.
- **Physics Compatibility:** Add `3d/physics_engine.web="GodotPhysics3D"` in `project.godot` so Desktop enjoys Jolt Physics while single-threaded `wasm32` runs rock-solid without threading traps.
- **Browser Audio Autoplay Policy:** Detect `OS.has_feature("web")` in `AudioManager`; defer/resync `bgm_player_*.play()` until the first `InputEventMouseButton`, `InputEventKey`, or `InputEventScreenTouch` unlocks the browser's `AudioContext`, preventing silent or out-of-sync music layers.
- **Custom HTML Loading Shell:** Style the HTML wrapper (`#status-progress` bar matching Tactical Air Command `#080f14` + `#00e5ff` cyan bar and game logo) so players see an instant branded loading bar while `.wasm` + `.pck` download.
- **Tab Visibility & Cursor UX:** Auto-pause active gameplay when the browser tab loses focus (`NOTIFICATION_APPLICATION_FOCUS_OUT` / `NOTIFICATION_WM_WINDOW_FOCUS_OUT`) and prevent `Exit`/`Quit` buttons or unsupported desktop window-size calls on Web.

### Desktop (Windows / macOS / Linux)
- **Packaging (`export_presets.cfg`):**
  - Export clean folder/zip distribution (`HeliTownHell.exe` + `HeliTownHell.pck`, `binary_format/embed_pck=false` for reliable Windows Defender/OS loader behavior and fast patching).
  - Apply identical asset `exclude_filter` so the desktop build shrinks from `3.55 GB` to `< 80 MB`.
- **Window & Display Settings (`project.godot`, `autoload/settings_store.gd`):**
  - Fix application name typo (`"ZIVA HELI TOWN HELLL"` → `"HELI-TOWN HELL"`).
  - Enable VSync by default (`window/vsync/vsync_mode=1`, `SettingsStore.DEFAULTS.vsync = true`) to eliminate screen tearing out of the box.
  - Provide proper multi-size `.ico` / high-res PNG application icon alongside `icon.svg` so the Windows taskbar & `.exe` icon look sharp.
- **Saves (`user://`):**
  - Stored in standard OS app-data directory (`%APPDATA%\Godot\app_userdata\HELI-TOWN HELL\` or explicit `config/custom_user_dir_name="HeliTownHell"` so renaming the display title never orphans player saves!).

---

## 10. Prioritized Checklist

Ordered strictly by dependency: **Blockers (P0) → Core Gameplay → Menus & Flow → UI Polish & Scaling → Performance → Packaging**.

### A. Blockers (P0)
- [x] **P0** | Fix exported pixel font loading by switching `FileAccess` `.ttf` byte read to `preload("res://src/effects/press_start_2p.ttf")` | `src/effects/floating_text.gd` | 15m
- [x] **P0** | Fix exported `.pck` / Web audio sample override loading (`ProjectSettings.globalize_path` → `ResourceLoader.exists/load`) | `autoload/audio_manager.gd` | 15m
- [x] **P0** | Strip 144 MB of embedded raw textures out of `universal_wheel_mesh.res` & `tank_*_mesh.res` into a shared external material | `assets/Enemy/tank_game_ready/*.res`, `scenes/enemies/assault_apc_visuals.tscn`, `scenes/enemies/shared/universal_wheel.tscn` | 45m
- [x] **P0** | Configure export `exclude_filter` to strip `3.09 GB` of `addons/`, `.blend`, `*backup*`, `tests/`, and `artifacts/` from builds | `export_presets.cfg` | 20m
- [x] **P0** | Fix `LoadingScreen` main-thread freeze by moving `_build_ui()` to `_ready()` (reusing `heli_model`) and guarding `force_draw` on Web | `src/ui/menus/loading_screen.gd`, `autoload/ui_flow.gd` | 25m
- [x] **P0** | Add Web platform guards: hide Quit/Exit buttons on Web, disable desktop window resize/reposition on Web, add WebAudio gesture unlock, and set `3d/physics_engine.web="GodotPhysics3D"` | `project.godot`, `autoload/ui_flow.gd`, `autoload/settings_store.gd`, `autoload/audio_manager.gd`, `src/ui/menus/main_menu.gd`, `src/ui/menus/pause_menu.gd` | 45m

### B. Core Gameplay Fixes
- [x] **P1** | Fix `Overdrive` pickup (`"Super"` → `"DevastationSuper"`), missing `"super_activate"` SFX key (`"super"`), and delta-time crash damping | `src/player/player_helicopter.gd` | 20m
- [x] **P1** | Block pausing during player death spiral (`player.is_dying`) and auto-pause active runs when window/browser tab loses focus | `src/ui/menus/pause_menu.gd`, `autoload/game_manager.gd`, `autoload/input_manager.gd` | 25m
- [x] **P1** | Reconcile persistent `Salvage` economy (settle extracted salvage clearly or unify salvage-to-credit conversion across HUD/Menus/Debrief) and harden `GameStorage.write_json` for Web IndexedDB | `autoload/game_manager.gd`, `autoload/profile_manager.gd`, `src/ui/menus/game_storage.gd` | 30m
- [x] **P1** | Expose Difficulty selector (`Casual` / `Normal` / `Hard`) in `VehicleSelectionMenu` wired to `CombatDirector.difficulty_level` | `src/ui/menus/vehicle_selection_menu.gd`, `autoload/combat_director.gd`, `autoload/game_manager.gd` | 35m
- [x] **P1** | Fix inaccurate control callouts in `LoadingScreen` tips and gate developer debug hotkeys (`F3`, `F6–F10`) behind `OS.is_debug_build()` | `src/ui/menus/loading_screen.gd`, `src/ui/debug_telemetry_overlay.gd`, `autoload/shader_manager.gd` | 20m
- [x] **P1** | Remove/disconnect legacy `UpgradeDialog` wiring in `MainGame` so `XpManager` + `LevelUpUi` is the sole active upgrade modal | `scenes/main_game.gd`, `scenes/main_game.tscn` | 15m

### C. Menus & Game Flow
- [x] **P1** | Redesign `DebriefScreen` (Game Over / Victory): show Cause of Death + Payout Breakdown card, make `DEPLOY AGAIN` restart immediately, add `HANGAR` shortcut, and rename `QUIT` → `MAIN MENU` | `src/ui/menus/debrief_screen.gd` | 45m
- [x] **P1** | Replace raw unstyled `ConfirmationDialog` & `AcceptDialog` popups with an in-canvas themed `TacticalModal` (Quit/Restart confirm, Flight Manual) | `autoload/ui_flow.gd`, `autoload/settings_store.gd`, `src/ui/menus/main_menu.gd` | 45m
- [x] **P1** | Re-enable **Flight Academy (Tutorial)** access from `MainMenu` (or Flight Manual) and fix `HangarMenu` Perks button affordability disabling + responsive column count | `src/ui/menus/main_menu.gd`, `src/ui/menus/hangar_menu.gd` | 35m
- [x] **P1** | Polish `SettingsMenu`: enable VSync ON & Telemetry OFF by default, add Graphics Quality (Outlines/Shadows) toggle, and streamline Fullscreen toggle (`F11` / `Alt+Enter` / UI button) | `src/ui/menus/settings_menu.gd`, `autoload/settings_store.gd`, `project.godot` | 40m

### D. UI/UX Polish & Responsive Scaling
- [x] **P1** | Configure fixed `1920×1080` internal resolution (`canvas_items`, `aspect="keep"` letterboxing, `allow_hidpi=true`, `1280×720` default window override) and unify `MainMenu`, `VehicleSelectionMenu`, `DebriefScreen`, and `LevelUpUi` container layouts without stretching | `project.godot`, `src/ui/menus/main_menu.gd`, `src/ui/menus/vehicle_selection_menu.gd`, `src/ui/menus/debrief_screen.gd`, `src/ui/level_up_ui.gd` | 1.5h
- [x] **P1** | Upgrade `MenuTheme` into the unified "Tactical Air Command" theme (2-font hierarchy, styled `HSlider`, `CheckBox`, `OptionButton`, `ScrollContainer`, `PanelContainer`, hover/press/focus states & SFX across all modals) | `src/ui/menus/menu_theme.gd`, `src/ui/menus/hangar_menu.gd`, `src/ui/menus/pause_menu.gd`, `src/ui/boss_decision_dialog.gd`, `src/ui/level_up_ui.gd` | 1.5h
- [x] **P2** | Upgrade `SurvivalHUD` clarity: add 4-weapon slot bar with reload indicator, active Combo multiplier (`x1.0–x6.0`) + decay bar, At-Risk Credits badge, and critical `0% FUEL` alert | `src/ui/survival_hud.gd`, `src/ui/hud.gd` | 1h
- [x] **P2** | Fix `LevelUpUi` centered pop-in pivot, add card hover/focus tweens & audio cues, and add animated credit payout count-up on `DebriefScreen` | `src/ui/level_up_ui.gd`, `src/ui/menus/debrief_screen.gd` | 35m

### E. Performance & Asset Optimization
- [x] **P1** | Downscale/cap oversized 2K–4K enemy & airframe PBR textures (`size_limit=512/1024` + VRAM compression) and convert `RaiderVisuals` from 16 eager `preload()`s to wave-staged caching | `assets/**/*.import`, `src/enemies/raider_visuals.gd` | 1h
- [x] **P1** | Implement object pooling for `Projectile` (`128` slots) + cached explosion `SphereShape3D` query, and pool/coalesce `XpDrop` & `Pickup` nodes with shared static meshes/materials (no coin outline pass) | `src/combat/projectile.gd`, `src/player/player_weapons.gd`, `src/loot/loot_manager.gd` | 1.5h
- [x] **P2** | Optimize `AudioManager` boot time (defer/cache BGM synthesis, remove per-frame `linear_to_db` loop) and throttle `CombatHUD` targeting redraws | `autoload/audio_manager.gd`, `src/ui/hud.gd` | 45m

### F. Platform Packaging & Verification
- [x] **P1** | Fix project title typo (`"HELI-TOWN HELL"`), set stable `custom_user_dir_name="HeliTownHell"`, configure Windows Desktop & single-threaded Web export presets + branded HTML5 loading shell, and verify both builds | `project.godot`, `export_presets.cfg`, `build/` | 1h

### Later (Out-of-Scope Ideas — Do Not Build in Phase 2)
- Custom keybinding remapper UI (current KB+M + dual-stick Gamepad presets cover standard layouts).
- Online leaderboards (local Top-10 Hall of Fame in `ProfileManager` is complete).
- Additional helicopter airframes or new biomes beyond Town, Desert, and Harbor.

---

## 11. Definition of Done

### "Playable" Checklist (Functional & Cross-Platform)
- [ ] **Zero Boot/Export Errors:** Game boots cleanly in < 3s on Desktop and < 4s in Chrome, Firefox, and Edge with a `.pck` under 60 MB and zero missing fonts, textures, enemy rigs, or audio errors.
- [ ] **Complete Loop Integrity:** Player can navigate `Main Menu → Tutorial / Hangar / Airframe & Difficulty Select → Loading → Waves 1–10 Combat → Level-Up Drafts → Pause/Settings → Boss Decision / Game Over → Instant Deploy Again / Hangar / Main Menu` with zero soft-locks or crashes across desktop and browser.
- [ ] **Browser-Safe Lifecycle:** Clicking or pressing a key unlocks WebAudio BGM and SFX, switching tabs auto-pauses combat, fullscreen works via the UI or `F11`, and the Web menus offer fullscreen in place of the desktop exit action.
- [ ] **Accurate Gameplay & Persistence:** All 4 weapons, painted salvo, flares, dash, super, pickups (`Shield`, `Overdrive`, `Fuel`, `Repair`, `Coins`, `XP`), missions, cargo, high scores, and permanent Hangar purchases apply accurately. Persistent data survives browser reloads (`IndexedDB`) and desktop restarts (`user://`).
- [ ] **Sustained 60 FPS:** Maintains 60 FPS during Wave 8–10 mixed ground and air combat across three consecutive runs, including during spawns and projectile bursts.

### "Looks Professional" Checklist (Visual, UX & Responsiveness)
- [x] **Cohesive UI Identity:** Every screen, tab, slider, checkbox, card, and confirmation dialog uses the unified **Tactical Air Command** theme (`MenuTheme` + in-canvas `TacticalModal` for Quit, Restart, Display Keep/Revert, and Flight Manual; 2-font hierarchy; zero raw default Godot gray popups or sliders).
- [x] **Distortion-Free Letterboxed Scaling:** Fixed `1920×1080` internal layout (`stretch/scale=1.5` preserving `1280×720` logical grid) with `aspect="keep"` renders razor-sharp with clean letterbox/pillarbox bars and 1:1 3D reticle/bracket alignment across `16:9` (`1920×1080`, `1280×720`), `16:10` (`1920×1200`), `21:9` ultrawide (`2560×1080`, `3440×1440`), and `960×540` frames.
- [x] **Readable Combat HUD:** Health, Fuel (with critical `0% FUEL` pulsing warning), 4-Weapon Slot Bar + Reload progress bar, Flares, Super, XP/Level, Wave Timer, Score, Combo Multiplier + Decay bar, At-Risk Credits, and Tactical Radar are scannable at a glance without overlap or default debug clutter.
- [x] **Tactile Feedback & Juice:** Every interactive control has distinct hover, pressed, focus, and disabled visuals + audio feedback (`ui_hover`, `ui_click`); screen transitions fade smoothly; `DebriefScreen` clearly communicates sanitized cause of death, new high score celebration, animated payout count-up, and itemized credit breakdown.

## 12. Implementation and Verification Summary — 14 December 2026

- **Release Builds Exported & Verified:**
  - **Windows Desktop (`build/desktop/`).** `HeliTownHell.exe` and its separate 29.4 MB `HeliTownHell.pck` booted cleanly. The build uses a custom icon and stable `HeliTownHell` save directory.
  - **Browser / HTML5 (`build/web/`).** The single-threaded build reached Wave 1, Pause, Restart confirmation, and Settings at 960 × 540. A music preference persisted across reload. The 47.3 MB Web pack includes all 22 external textures used by the eight imported enemy aircraft rigs. The Web showroom uses a single unshadowed key light and emissive fixtures.
  - Cold boot timings across browsers, WebAudio activation, and full browser combat and save coverage remain open.
- **Automated Regression & Performance Suites Passed (Godot 4.8):**
  - `test_aircraft_results_layout.gd`: `47/47 PASS` (`1280×720`, `960×540`, `1920×1080`, `2560×1080`).
  - `verify_vehicle_selection.gd`: `15/15 PASS`.
  - `test_debrief_menu_match.gd`: `17/17 PASS`.
  - `test_menu_navigation_edges.gd`: `29/29 PASS` (Hangar upgrades, protected loading, Pause/Restart `TacticalModal`, queued `LevelUpUi` → `BossDecisionDialog`, `DebriefScreen` redeploy, Display Keep/Revert rollback, and `FlightAcademy` launch).
  - Rendered navigation passed 43 checks and captured seven window sizes from 800 × 450 through 3440 × 1440. Debrief, Aircraft Selection, Main Menu, and Level Up share the same aspect-preserving canvas. The mission HUD renders below the menus.
  - Controller integration passed 71 checks, including mission extraction, Pause, XP selection, disconnect recovery, and redeployment. The menu guard suite passed all 13 checks. Several tests report retained ObjectDB instances at shutdown.
  - The 24-enemy rendered fixture on a GTX 1650 measured 7.8 ms at the 95th percentile during flight.
