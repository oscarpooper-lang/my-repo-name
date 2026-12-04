# RUN FROM MONSTERS UI — development build

## Status

**Not yet production-complete or Studio-verified.** This build includes quest and leaderboard snapshot views, mock quest claiming and purchasing, session-local remapping for the UI-owned combat actions, a marketplace prompt adapter, a collapsible preview switcher, ViewportFrame lighting properties, modal scaling and a shared animation clock for several animations. Important integration and testing limitations are listed below.

All `.luau` application files start with `--!strict`. They passed a standalone Luau syntax check and Roblox-aware static analysis using luau-lsp 1.70.1 and downloaded Roblox API definitions. This is not a Roblox Studio play test; no Roblox session or user-supplied rendering stand-in was available to execute the UI.

## Art direction

Horror-chrome style: near-black panels, thin signal-red strokes, gold active states, condensed Oswald display type, slanted tab silhouettes, and chamfered plates with red corner notches. Shared tokens live in `UITheme.Chrome`; the lobby tab bar, title strip, and modal frames are built from `UIKit.SlantedTab`, `UIKit.BannerStrip`, `UIKit.ChamferPanel`, and `UIKit.ArcadeModal`. In-round role identities are unchanged (Runner slate-cyan, Monster crimson-obsidian) so teams stay readable at a glance. The slanted/angled shapes are composited from opaque same-color pieces (no background cutouts), so they render cleanly over the live 3D viewport.

## Installation

1. Create `ReplicatedStorage/RUN_FROM_MONSTERS_UI`. Insert `GameBridge` from the root files as a ModuleScript (without the `.luau` extension). (`UITheme` and `UIAnimator` also exist at root as thin legacy shims; new installs should require `Core/UITheme` and `Core/UIAnimator` instead.)
2. Create folders `Core`, `Components`, `Views`, and `Controllers` inside that folder. Insert each application's file from the corresponding directory as a ModuleScript, named without `.luau`.
3. Add `ClientBootstrap.client.luau` as a LocalScript in `StarterPlayer/StarterPlayerScripts`, named `ClientBootstrap`. Do not put it under ReplicatedStorage.
4. Run a Studio play test. If no usable `StateSync` or `RoundFeedback` RemoteEvent exists, the local preview selector appears. HIDE/SHOW collapses its toolbar. The selector supports Lobby, Deploying, Runner, Monster, Ended and Spectate, plus mock events. Preview does not send any remote requests, even if some real remotes exist. Preview data and rewards are only local and temporary.

Use the files in this archive together, replacing previous chat copies. The `tests` directory contains offline stand-in test fixtures, not Roblox ModuleScripts; do not copy it into the game.

## Network integration — provisional, not a backend implementation

Remote names are searched recursively under ReplicatedStorage (once at startup, plus live re-discovery when remotes arrive late). The actual game must implement and validate the contracts, or adapt `GameBridge` (`GameBridge.CONFIG` is the only table that needs editing):

- `StateSync` (RemoteEvent): sends a snapshot table of client-visible state. `RoundFeedback` (RemoteEvent) sends an event-name string and a payload table.
- `PunchRemote` (RemoteEvent): `(charge, released)`. `GodzillaCommandEvent` (RemoteEvent): an ability ID. `RunnerAction` (RemoteEvent): a runner action ID. The server must independently validate role, timing, cooldowns, location, targets and action eligibility.
- `PurchaseItem` and `EquipItem` (RemoteFunctions) take `(itemId)` and `(itemId, category)` respectively and return `{Success = boolean, Message = string?}`. The server owns the catalog, price, balance, ownership and equip eligibility. Client-supplied preview prices must never be trusted.
- `ClaimQuest` (RemoteFunction): `(questId)`, returns `{Success = boolean, Message = string?}`. The server must atomically validate progress and prevent duplicate rewards. Quest IDs and progress in this client are not authority.
- `ReturnToLobby` (RemoteEvent) requests the lobby transition. In live mode, the server must publish updated phase/role; the button does not unilaterally decide them.
- Live shop/locker state uses `ShopCatalog` and `LockerItems`. Quest entries use `Quests = {{Id, Name, Progress, Goal, Reward, Claimed}}`; leaderboard entries use `Leaderboard = {{Name, Value, Label}}`. These are proposed schemas: missing data yields an empty screen. For the shop, entries require the fields in `ShopItem` inside `Views/ShopView.luau`, including a Color3 `Accent` and one of the procedural `IconKind` strings.
- Radar consumes `RadarPositions`, an array of normalized Vector2 offsets supplied by the server; it does not invent enemy positions. Spectator selection follows available living player Humanoids locally.
- Marketplace items in the `GAMEPASSES & COINS` category may provide `ProductKind = "GamePass"` or `"DeveloperProduct"` and a positive integer `ProductId` in the server catalog. The client opens the corresponding native Roblox purchase dialog. This does **not** grant an entitlement: the game must supply the real product IDs, securely verify gamepass ownership on the server, and integrate developer-product fulfillment into its single server-side `ProcessReceipt` handler. Missing product metadata disables the button. Preview never opens a real prompt; its sample products use mock coins only. A dialog opening is not proof of purchase.

These contracts have not been checked against the user's existing game. Integrating them without server validation would be unsafe.

## Settings integration

`Controllers/SettingsController` applies master × category volume to existing `SoundGroup` objects named `Music` and `SFX` under SoundService; the game must assign its sounds to the appropriate groups. Ungrouped audio and newer audio graphs are not controlled. Settings are also exposed as local player `Setting_*` attributes so game-specific systems can opt in; those attributes are not persistent storage.

The UI itself consumes `HideParkourHUD`, `ShowControlsHints`, `VFXQuality` (speed lines and icon orbit), and `ScreenShake` (shared HUD shake). Icon orbits are also suppressed for touch-only devices. The remaining graphics/gameplay options require game-side systems that consume the attributes. The CONTROLS page supports keyboard/mouse remapping for the ten UI-owned actions (BREATH, MODE, CLAW, TAIL, STOMP, ROAR, POSE, PUNCH, DASH, SLIDE): click a key button, then press the replacement (Esc cancels, conflicts and reserved keys report in the status line). Bindings are stored in local-session player attributes; reset restores the mouse defaults. Movement keys, Space, Tab and Escape remain reserved, and Roblox's standard jump binding is not remapped. The UI-owned handlers send action requests and may conflict with existing game handlers unless integrated deliberately. Shift-lock and audio/VFX behavior in an existing game cannot be guaranteed without that integration.

## Offline checks included

The application files passed a Luau compiler syntax check and Roblox-aware static analysis. With the open-source Luau command-line runner installed, run:

```text
python3 tests/run_quality_gates.py
python3 tests/run_network_test.py /path/to/luau
python3 tests/run_animator_test.py /path/to/luau
python3 tests/run_bindings_test.py /path/to/luau
python3 tests/run_marketplace_test.py /path/to/luau
python3 tests/run_ui_smoke.py /path/to/luau
python3 tests/run_ui_smoke.py /path/to/luau --touch
```

The quality gates need only Python (strict headers, API surface, teardown coverage across all 38 modules). The other runners need a Luau CLI (`luau` or `luau-analyze`); the UI smoke suite assembles every module into one file, so it also catches cross-module require/shape mistakes.

To reproduce the Roblox-aware static analysis with luau-lsp 1.70.1 and a separately downloaded Roblox `globalTypes.None.d.luau` definitions file:

```text
python3 tests/run_typecheck.py /path/to/luau-lsp /path/to/globalTypes.None.d.luau
```

The type-check tooling is not required at runtime. Definitions are available from `https://luau-lsp.pages.dev/type-definitions/globalTypes.None.d.luau`; choose a version compatible with your Roblox Studio API. The supplied script generates a temporary project sourcemap.

These stand-ins check preview remote isolation, listener behavior, mock quest/purchase/cooldown/countdown logic, shared animation-clock teardown, key-binding validation, and marketplace prompt dispatch. The UI stand-in also constructs the client bootstrap, checks that every listed icon has multiple parts, and exercises a few mock navigation, purchase, claim, settings, binding, phase transitions and cleanup in desktop and touch configurations. It uses simplified objects and signals rather than the Roblox engine. They do **not** emulate Roblox UI rendering, actual `TweenService`, server/client replication, physics, audio, latency or performance. They do not cover the entire UI. The test fixture files are `.luau.txt` fragments assembled by the Python runners.

## Remaining work and Studio acceptance checklist

- Run Studio's own strict type checker against the target game's current API and resolve any differences from the external definitions and generated sourcemap.
- Perform live desktop, touch, gamepad and multiple screen-size tests. Some fixed-size HUDs, input focus, small-screen hit targets, modal layering, camera behavior and animation overlaps remain unverified. Adaptive scaling does not by itself guarantee usable small-screen layouts.
- Integrate real server systems and exercise real snapshot updates, leaderstats updates, reconnects, rejected and delayed requests, concurrency and authorization. Live data initial defaults and event contracts need tailoring to the game.
- Integrate game-side consumers for remaining settings, production marketplace verification/fulfillment, and game-specific controller/action semantics. Extend key remapping for gamepad or other game-managed inputs if needed. The user's complete original design and engineering criteria have not all been established as satisfied.
- Profile geometry count, viewport rendering, subscriptions, tween cancellation and repeated open/close transitions on mobile. Offline teardown is asserted (zero leaked frame connections, all ScreenGuis destroyed), but on-device profiling and adaptive quality tiers still need a Studio session.
- Supply content the code cannot generate: fill `UISounds.Ids` with real asset IDs (the UI is silent until then) and upload the icon atlas referenced by `IconRegistry.ATLAS_ASSET_ID` (currently `rbxassetid://0`, so badges render as styled placeholders; 11 entries are explicitly tagged `PH`).
- Test each dock button, all tabs, item selection, purchase confirmation/cancel, equip, quest claim, sliders/toggles, role/phase switching, touch hold/release, spectate, return request, repeated construction/destruction, and server failures in Studio. Verify no mock data leaks into live mode.

The sample data is explicit preview content and is not a claim about any user's actual game state.

## AAA Perspective, Optical Distortion & Tactile Surface Upgrade

This build adds three `--!strict` core engines under `Core/`:

- **`Core/PerspectiveRig.luau`**: Mounts HUD modules (`RunnerHUD` kinetic cluster, `MonsterHUD` ability console & sonar radar) onto invisible, non-collidable, camera-locked 3D `Part` + `SurfaceGui` curved visor planes in `workspace.CurrentCamera` with 6-DOF second-order spring inertia (look-lag, wall-run/strafe banking roll, velocity Z-pull, breathing bob, and physical combat recoil impulses). Automatically falls back to 2D `ScreenGui` on Touch devices or when `Settings.PerspectiveHUD` is turned off.
- **`Core/DistortionFX.luau`**: Procedural full-screen optical distortion & post-processing engine — RGB chromatic aberration edge fringes, cyan/crimson chromatic split ghost text (`AttachChromaticText`), 16 radial speed-warp streaks, multi-ring optical shockwaves + camera FOV punch, horizontal glitch slice tears, heat-haze shimmer bands, and `Lighting` `BlurEffect`/`ColorCorrectionEffect` modal Depth-of-Field.
- **`Core/SurfaceFX.luau`**: Replaces flat solid fills with procedural smoked-glass specular gradients, micro-scanline carbon weave, 4-corner aerospace L-brackets, glowing energy conduits, and interactive 3D cursor-tracking parallax tilt + holographic foil reflection on cards and ability slots.

### Studio Verification Controls
- Open **DEV** toolbar (bottom-left in preview mode) for 1-click **GLITCH**, **SHOCK**, **3D HUD**, **DAMAGE**, **BEAM**, **RUNNER**, and **MONSTER** tests.
- Open **SETTINGS** to toggle **3D Curved Visor Perspective HUD**, **Optical Distortion & Chromatic FX**, **Modal Depth-of-Field & FOV Punch**, and **3D Holographic Card Parallax Tilt**.
