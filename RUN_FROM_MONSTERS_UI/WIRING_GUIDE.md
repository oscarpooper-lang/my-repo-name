# RUN FROM MONSTERS UI v2 — Quick Wiring Guide

## 1. Studio Setup (2 Minutes)
1. Create a folder `ReplicatedStorage/RUN_FROM_MONSTERS_UI`.
2. Add `GameBridge` (ModuleScript) inside it, plus subfolders `Core`, `Controllers`, and `Views` with their corresponding ModuleScripts.
3. Place `ClientBootstrap.client.luau` as a LocalScript in `StarterPlayer/StarterPlayerScripts`.

## 2. Activate Your Icon Atlas + Replace Genre Placeholders
1. Upload `Neon Cyber Arcade Icon Atlas.png` to Roblox Asset Manager.
2. Open `Core/IconRegistry.luau` and paste the uploaded ID into:
   ```luau
   IconRegistry.ATLAS_ASSET_ID = "rbxassetid://YOUR_ATLAS_ID"
   ```
   All 37 verified Tokyo Kaiju / Arcade icons (`Monster`, `Claw`, `Beam`, `Dash`, `Runner`, `KaijuWarning`, `Flame`, `Radiation`, `Coin`, `Shop`, `Locker`, `Quests`, `Leaderboard`, etc.) will immediately render with pixel-exact valley-cut `ImageRectOffset` / `ImageRectSize`.
3. The 11 concepts without a genre match in the atlas (`TailWhip`, `GroundStomp`, `KaijuRoar`, `KaijuPose`, `RunnerPunch`, `RunnerSlide`, `RunnerTrail`, `DodgeFX`, `SpectateCam`, `CityBuilding`, `MapVote`) render clean cyber-framed placeholder badges (`PH` corner tag). Swap any of them by dropping an `AssetId = "rbxassetid://..."` into its entry in `IconRegistry.luau`.

## 3. Wire to Your Existing Game (Zero View Edits Needed!)
Open **`GameBridge.luau`** and choose whichever integration fits your existing codebase:
- **Existing Remotes**: Edit `GameBridge.CONFIG.Remotes` to match your exact RemoteEvent / RemoteFunction names, and map any custom snapshot keys in `SnapshotFieldMap`.
- **Attributes / Humanoid / leaderstats**: Edit `GameBridge.CONFIG.AttributeBindings` — `Humanoid.Health` and `leaderstats.Coins`/`Wins` auto-bind out of the box!
- **Direct Client Push (from your existing `ParkourController` / `GodzillaController`)**:
  ```luau
  local GameBridge = require(ReplicatedStorage.RUN_FROM_MONSTERS_UI.GameBridge)
  GameBridge.PushState({ MovementState = "WALL_RUN", MovementSpeed = 42, FlowMomentum = 0.85 })
  GameBridge.SetAbilitiesFromConfig("GODZILLA", GameConfig.Kaijus.Godzilla.Abilities)
  GameBridge.SetActionHandler("Ability", function(abilityId)
      -- forward directly into your existing Kaiju combat controller!
  end)
  ```

## 4. Built-in Roblox UI Protection (`Core/SafeZone.luau`)
- All interactive HUDs use `Enum.ScreenInsets.CoreUISafeInsets` (never overlapping the 58px Unibar/Experience Controls, Chat, Voice Mic, or notches).
- Top-right `CurrencyPill` & `KillFeed` automatically shift left when Roblox's `PlayerList` is enabled.
- Bottom-center `KaijuAbilityBar` & `SpectatorBar` automatically lift above Roblox's `Backpack` hotbar when enabled.
- Touch devices automatically clear Roblox's `DynamicThumbstick` (bottom-left) and `JumpButton` (bottom-right).
- The `DEV` preview toolbar lives collapsed at the bottom-left so it never touches the Topbar.
