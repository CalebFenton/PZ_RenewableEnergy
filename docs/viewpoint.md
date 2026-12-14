# Project Viewpoint compatibility: research notes

Research for a later plan to make the mod work well under [Project Viewpoint](https://steamcommunity.com/sharedfiles/filedetails/?id=3809306528), a ZombieBuddy Java mod (mod id `Viewpoint`) that draws the game in true 3D, first and third person. Nothing here has been built or tried in game. The facts come from reading Viewpoint **0.1.6.1** (`viewpoint/build.properties`, dated 2026-10-16) decompiled, its Lua, vanilla 42.21.0 decompiled (`pzdec2:` below), and the packs that target it. Paths like `world/TileMeshes.java:119` are in the decompiled `viewpoint` package; recheck them after a Viewpoint update, since it is alpha and changes often. `[INFERENCE]` marks what was reasoned rather than read. Steam's GetPublishedFileDetails (2026-11-05) lists Viewpoint public, last updated 2026-10-15, 804,847 subscribers.

We read Viewpoint's code only to interoperate with it. Its licence (proprietary, all rights reserved) forbids redistributing, modifying or "decompiling for reuse", so copy nothing from it into this repository; a pack of our own assets registered through its public Lua call bundles none of its files.

## Getting the sources again

Viewpoint, pz3d and the example packs download anonymously; the game's bundled Java runs Vineflower (see `DEVELOPMENT.md`, Ground truth, for `/tmp/pztools/vineflower.jar`). steamcmd's first run only updates itself; run the `workshop_download_item` line twice.

```sh
mkdir -p /tmp/steamcmd && cd /tmp/steamcmd
curl -sSL https://steamcdn-a.akamaihd.net/client/installer/steamcmd_osx.tar.gz | tar xz
./steamcmd.sh +force_install_dir /tmp/steamcmd/dl +login anonymous \
    +workshop_download_item 108600 3809306528 +workshop_download_item 108600 3810302175 \
    +workshop_download_item 108600 3807334881 +workshop_download_item 108600 3810051489 +quit
W=/tmp/steamcmd/dl/steamapps/workshop/content/108600
"$HOME/Library/Application Support/Steam/steamapps/common/ProjectZomboid/Project Zomboid.app/Contents/PlugIns/jre-aarch64/Contents/Home/bin/java" \
    -jar /tmp/pztools/vineflower.jar -dgs=1 --silent "$W/3809306528/mods/Viewpoint/42/media/java/client/Viewpoint.jar" /tmp/steamcmd/vpsrc/
```

- `3809306528`: Viewpoint. Lua in `mods/Viewpoint/42/media/lua/client/` (`Viewpoint_Interact.lua` is the menu harvester).
- `3810302175`: "6282 3D models for Viewpoint [sour_kisel]" (mod id `PZVoxelStudioViewpoint`, v0.16.1, 285.9 MB on the page, 348 MB on disk, 10,173 binds). `common/media/lua/client/PZVoxelStudioViewpoint.lua` registers 16 manifests in `common/media/voxel-studio/`.
- `3807334881`: pz3d 0.9.13 (mod id `pz3d`), another ZombieBuddy 3D renderer. Public, updated 2026-11-04, 73,346 subscribers. Not decompiled (no licence).
- `3810051489`: sour_kisel's pz3d pack (mod id `PZVoxelStudio`): `common/media/pz3d/assets/assets.json`, the same meshes.
- Plysken Solar Revolution (`3725311427`, subscribed locally): `42.1/media/lua/client/PSR/PSR_Viewpoint.lua` and `common/media/viewpoint/psr.properties`, the smallest working example, and a solar mod like ours.

## Loading and platform

- Client-only Java mod: mod.info has `require=\ZombieBuddy`, `ZBVersionMin=2.3.0`, `javaJarFile=media/java/client/Viewpoint.jar`, `versionMin=versionMax=42.21`. If a server doesn't list it, the client runs Viewpoint's Lua itself (`ModLua.java:13-45`, from `Hooks.java:381-383`), so players can bring it to any server [INFERENCE: not seen in game]. It sends no client or server commands and patches no object sync, mod data or `transmit*`. Our interop must be client-side and optional.
- Pinned to one game build: `platform/BuildPin.java:13-14` compares `projectzomboid.jar`'s SHA-256 with Build 42.21.0's; first person stays off on a mismatch. Our installed 42.21.0 matches.
- ZombieBuddy is a Java agent: `ZombieBuddy.jar` in the game's `Contents/Java/` plus `-javaagent:ZombieBuddy.jar`, and both mods enabled. It asks once to approve Viewpoint.jar's hash (`~/.zombie_buddy/mod_approvals.json`). Our harness (`dev/harness/bin/run-client.sh`, `lib/harness.sh`) passes no agent and writes a fixed three-mod `default.txt`, so it can't load Viewpoint as it stands.
- macOS can't run it. The blocker is GL 4.2-4.5 API use against macOS's GL 4.1: `GL45.glCreateTextures` (`render/CellLightPages.java:46`), `GL44.glBufferStorage` (`render/FrameStream.java:83`), `GL43.glMultiDrawElementsIndirect`, which also draws packs (`render/PackDraws.java:105`), `GL43.glDispatchCompute` (`render/IrisFrame.java:306`); shaders enable `GL_ARB_gpu_shader5`. Texture units top out at 45 (`platform/Gl.java:12-41`). The setup window warns (`platform/UnsupportedGraphics.java:14, 31-39`).
- The Apple Silicon patch (`3812168749`, mod id `ViewpointMac41Patch`) targets Viewpoint **0.1.6**: its installer pins the 0.1.6 jar's hash, and installing puts back its own patched 0.1.6 jar, a downgrade from 0.1.6.1. Its `CREDITS.txt` says Viewpoint's permission to modify was not obtained; its page is titled OUTDATED. Unusable for us. In-game checks need Windows or Linux.
- O toggles 3D, Shift+O first/third person, middle mouse toggles the cursor, Delete opens settings. `FP.renderWorld` (`FP.java:99-155`) returns false with 3D off and for any player index ≠ 0, so vanilla `IsoCell.render` runs then: one session can compare both views, and split-screen players 2-4 always get vanilla.
- Lua API, global `Viewpoint` (no Lua events):
  - `Viewpoint.ModelPacks.register(modId, manifestPath) -> boolean` (`ModelPacksLua.java`).
  - `Viewpoint.View.next()`: `"first"` means 3D is off, `"third"` first person is on, `"isometric"` third person is on; `View.cycle()` (`FP.java:286-292`).
  - `Viewpoint.Mouse.worldX()/worldY()`: the 3D hit, cursor mode only. `Viewpoint.Loot.setEnabled(bool)`.
  - Also `FrameCaps`, `Keys`, `Pads`, `ReliefMap`; none touches objects or binds. Lua globals `ViewpointInteract`, `ViewpointLoot` are not extension points.
  - Detect it with `Viewpoint and Viewpoint.ModelPacks`.

## How Viewpoint draws a tile object

Per object, in order (`world/WorldMesher.java:157-173`, `world/TileMeshes.java:59-137`):

1. **A model-pack bind on the main sprite** wins, including over a sprite model (`world/PackGather.java:34-50`), but only within the pack ring, with packs on, and once the OBJ has **loaded**; until then the object takes the next path and its level rebuilds when the model arrives (`ChunkBuilds.java:118`).
2. **A vanilla sprite model** (`getSpriteModel()` with a model script): drawn through vanilla `IsoObjectModelDrawer.renderMain` (`models/Models.java:143-170`). Its **attached and overlay sprites are not drawn** (`WorldMesher.java:111, 163-165`), as in vanilla iso (`pzdec2: zombie/iso/IsoObject.java:3538-3586`). Only within ring ≤ 5 chunks of the camera's chunk, hysteresis to 6 (`ChunkWalk.java:237`); drawn per frame if near (ring ≤ 2) or in the view cone. Beyond the ring the level is rebuilt without models and the object takes the tile path on its tile sprite: no imposter. Its pick box is the ⅓-storey box, not the model (`interact/LootBoxes.java:67-96`).
3. **Floor-layer sprites** (`renderLayer == 1` or `solidfloor`): flattened, with overlay and attached sprites, into baked floor art (`world/FloorGather.java:139-166`), only while the setting `floors.baked` is on (`WorldMesher.java:167`). With it off they take the tile path.
4. **Everything else**: plants become crossed cards; walls, windows and doors edge quads; otherwise the tile's vanilla `"game"` tile geometry (`TileMeshes.java:119-133`) with the sprite texture mapped on. If `"game"` has none, it asks `TileDepthTextureAssignmentManager.getAssignedTileName("game", sprite.name)` and uses that tile's `"game"` geometry (:121-129). Mod-id geometry and depth textures are never read; the assignment name map is.
5. **No geometry**: a vertical quad on the N or W edge if the sprite has `cutN/W` or a DoorWall, Window, collide, Hoppable, TallHoppable or transparent N/W flag; otherwise `TileMesh.EMPTY`, **not drawn** (`TileMeshes.java:101-117`, `WorldMesher.java:125`), overlays included. `IsHigh`/`IsLow` are never read.

`TileMeshes` caches each sprite's mesh by sprite **identity** for the session, EMPTY included; only a memory-LRU sweep evicts, and a new game doesn't clear it (`TileMeshes.java:25, 38-48, 238-263`).

Attached anim sprites and `overlaySprite`:
- On an **unbound** object they are painted onto the parent's tile mesh (`WorldMesher.java:212-269`; on walls by their `attachedN/W` flags); pixels outside the parent's shape are lost.
- On a **bound** object each is drawn only if its own sprite name has a bind, placed by its own bind in the square's frame; unbound ones are dropped (`PackGather.java:38-45, 52-60`). The parent bind's transform is not inherited (`world/Recipe.java:124-142`), nor offsets, tint, alpha or frame.

Rebuilds: `ChunkCache.invalidated` (`world/ChunkCache.java:368-374`) listens to player 0's `FBORenderLevels` only, for CORPSE, ITEM_*, OBJECT_*, CREATE, REDRAW, TREES (mask `6110L`, :56); LIGHTING and cutaways don't rebuild. Invalidations coalesce per (chunk, level) within a frame (`world/MutationInbox.java:69-95`). Each rebuild regathers the **whole 8×8 level on the game thread**; only meshing goes to 1-4 workers (`ChunkBuilds.java:37-52, 92-139`). Levels within `chunks.atOnceRing` (1 chunk) rebuild synchronously with a 150 ms fade; others queue under a 3-9 ms per-frame budget and fade over 400 ms. An unchanged recipe fingerprint swaps with no fade (`ChunkBuilds.java:129-130, 188-195`). No other rate limit.

Setters that invalidate (`pzdec2: zombie/iso/IsoObject.java`): `setSprite(IsoSprite)` :2008-2015 (game thread); `addAttachedAnimSpriteInstance` :1848-1859, `RemoveAttachedAnims` :3305-3318, `RemoveAttachedAnim` :3320-3330 (with `fboRenderChunk`); `setOverlaySprite` :4950-4960; `setCustomColor` :4412-4415. **Not:** `setAttachedAnimSprite(list)` :1836-1838, direct list edits, and `setSpriteModelName` :6261-6265. A model swap on an object already in the modelled list shows next frame (`Models.java:40-53`); an object that gains a model without an invalidation stays on the tile path until a rebuild. `setSprite(String)` (:2017-2023) makes an unnamed sprite that binds and the cache won't match; use manager sprites [INFERENCE].

Ground items: vanilla `WorldItemModelDrawer` when 3D ground items are on, the item has a world model, and the level is within the models ring; else a flat decal (`world/FloorDecals.java:43-75`, `WorldMesher.java:383-385`). Vehicles draw vanilla's prepared render data (`models/VehicleCapture.java:24-73`) [INFERENCE: part `setModelVisible` is honoured, since it changes that data].

## Geometry without a pack

Lua can reach vanilla's tile geometry: `TileGeometryManager` and `TileDepthTextureAssignmentManager` are exposed (`pzdec2: zombie/Lua/LuaManager$Exposer.java:1678, 1681`). Lua can't build geometry objects, but can pass Java lists through. Our `common/media/tileGeometry.txt` holds only `VERSION = 2` (it exists so our depth maps load; `dev/harness/lib/art/tilefile.py:39-43`), so today Viewpoint finds nothing. Two routes, both [INFERENCE, untested]:

- **A. Copy our own geometry into `"game"`.** Author boxes for `renewable_energy_0x` with the debug Tile Geometry editor into our `tileGeometry.txt`, then at OnGameBoot/OnGameStart run `tgm:copyGeometry("game", ts, col, row, tgm:getGeometry("cf_renewable_energy", ts, col, row))` per tile (`TileGeometryManager.java:73-121`). Guard with `getModIDs()`: `getModData` returns null and the call throws for a mod without the file (:84-104). Vanilla uses geometry only in the editor and debug draw (`TileGeometry.java:147-162`), so iso rendering shouldn't change.
- **B. Borrow a vanilla tile's shape:** `TileDepthTextureAssignmentManager.getInstance():assignTileName("game", "<our sprite>", "<vanilla tile>")` (:87-89, a map write). Vanilla applies assignments to depth textures only at load (:73-85), so iso depth shouldn't change until the next re-init.
- Caveats for both: inject before Viewpoint first meshes our sprites, since the `TileMeshes` cache keeps EMPTY; both managers re-init in `GameWindow.initShared`, `Core.ResetLua` and `IngameState.exit`, wiping the edit, so re-inject after each; pressing save in the debug editor writes our entries into the game's own `tileGeometry.txt` (`TileGeometryManager.write`, :123-125). It is a hack against vanilla data. Gain: a shape at every distance, which packs (6 chunks) and sprite models (5) don't give.

## Model packs

Registration (`packs/ModelPacks.java:37-64, 179-197`):
- `modId` must be the mod.info `id`, ours `cf_renewable_energy`. A leading `media/` is stripped, `\` becomes `/`, and the file is looked for in the game-resolved version folder (`42.1/media` for PSR), then `common/media`.
- Each (modId, path) registers once; a manifest is never re-read, and `ModelPacks.clear()` has no caller, so packs persist for the JVM session. All of a mod's manifests share one toggle, `packs.<modId>`, under World/Model packs.
- Later registrations win on the same sprite (`ModelPacks.rebind`, :145-156); within one file the last line wins. Lua can't read other packs' binds.
- Register on `OnGameBoot`, `OnGameStart` and at file load, inside `pcall`, as both example packs do.

Manifest grammar (`packs/PackManifest.java:25-91`); other keys, `version` included, are ignored silently; `#` comments; at most 5 errors are logged as `[Viewpoint] model pack <id>: ...`:

```properties
id=renewable-energy
name=Renewable Energy
model.<modelId>=<obj path relative to this file>
bind.<exact IsoSprite name>=<modelId>,<degrees>,<x>,<y>,<z>,<scale>
```

- Exact, case-sensitive `IsoSprite.name`; no wildcards. Mod tilesets work (PSR). A bind needs exactly 6 fields and scale > 0; one naming an undeclared model is dropped. Vanilla roof sprites can't be bound (`PackGather.java:62-70`).
- `degrees` turns about the vertical: positive sends east to south, clockwise seen from above (`world/Cook.java:203-205`, `ObjReader.java:136`, `shaders/lib/pack_model.glsl`). Ignored on stairs.
- `x, y, z`: added after rotation, world east, south, up, in tile units; one storey is √6 = 2.4494896 units. `scale` is uniform, applied before rotation.
- One bind line per facing sprite; no facing field.

Mesh and texture (`packs/ObjReader.java`, `PackLoads.java:82-92`, `ArtReader.java`, `render/PackArt.java`, `render/PackArena.java`):
- OBJ only (`v`, `vt`, `vn`, `f`, `mtllib`). +X east, +Y south, +Z up; 1 unit = one tile width; origin at the tile centre on the floor. A mesh lying in [−0.02, 1.02] in X and Y and spanning over 0.7 in both is shifted by −0.5 (`ObjReader.java:51-70`).
- Faces are one-sided; normals are flat, computed by Viewpoint. sour_kisel ships doubled copies where both sides show.
- One material: the first `map_Kd` PNG of the `mtllib`. `Kd`, vertex colours, normal, roughness and emissive maps are ignored. A palette PNG with UVs on swatches works (PSR).
- Shared 2048² atlas pages with an 8 px gutter: UVs within 0..1, texture at most about 2040² [INFERENCE on the cut-off]. A model at most 131,072 vertices and 1,048,576 indices (`PackArena.java:14, 31`). Models are deduplicated by file and load on demand.
- No `mtllib`, `map_Kd` or triangles: the model fails and its sprites keep the tile path.
- Settings: `graphics.modelPacks` (on), `lod.packRing` (6 chunks, range 0-16, hysteresis +1; beyond it bound sprites take the normal path, empty for ours), `memory.packMiB` 768 MiB. No LOD or imposter. Nothing draws beyond min(chunk grid, 19)/2 ≤ 9 chunks (`core/View.java:52-54`).

### What the existing packs do

- **sour_kisel** (16 manifests, 9,240 models, 10,173 binds): not mostly pre-transformed. 4,291 binds are identity, 1,410 use `degrees`, 5,750 an offset; 383 models carry four facings each. State by sprite swap gets separate binds (lit lamps); state without a sprite change isn't shown. Container fill overlays are mostly unbound (38 of 1,641), so shelves look empty: no overlay convention to copy.
- **PSR**: 35 models, 35 identity binds, one per sprite in its own frame, one 17×1 palette PNG for all, 1.2 MB. It binds its battery-fill overlays: 25 sprites, each an OBJ of just the batteries, one per charge colour.
- **Generators**: sour_kisel binds all 16 `appliances_misc_01_0..15` (red = yellow frame, old, inverter), each model the S facing at 0°, other facings turned plus a per-facing offset up to 0.136 tile (`package-12/13/14.properties`). Our gas kit, drawn in the tile frame (`,0,0,0,0,1`), lands within 1-5 cm of the frame and inverter bodies, but 15-16 cm from the old generator's intake for S and E (`_4`, `_5`). Pipes clear every mesh by ≥ 4.7 cm. Fixes: a second manifest, registered only when `PZVoxelStudioViewpoint` is active, binding kit tiles with the generator's own `degrees,x,y,z`; or nudge the old intake (2D cost). Re-measure on every pack update (9 updates in a month).
- **Licences**: neither sour_kisel pack nor PSR has a licence; the pz3d manifest marks every sour_kisel asset `"allowRepack": false`, and the generators are by community artists (yaFffpy, TERKIN). Aligning to their published numbers and measured bounds is fine; copying, repacking, deriving or referencing their files is not.

## Interaction

**Look mode** (default; cursor captured at screen centre, `input/MouseButtons.java:28`):
- A ray picks among boxes for objects on the player's 3×3 squares that `canReachTo` (`interact/LootTargets.java:84-120, 276-316`). Excluded: floor-flagged objects, walls unless a door, window, thumpable, switch or hoppable, trees, curtains, barricades, plants, ground items. Objects with containers are always targets. In MP, safehouse squares the player may not loot are skipped (:99).
- Box: an empty-mesh or sprite-model object gets 1×1 by ⅓ storey, an N/W edge owner a slab; a bound object its model's bounds (`LootBoxes.java:55-98`).
- After a 150 ms rest, `ViewpointInteract.harvest` (`Viewpoint_Interact.lua:245-272`) calls vanilla `ISWorldObjectContextMenu.createMenu(playerNum, {object}, isoX, isoY)` hidden, with halo text and the debug menu muted. It re-harvests when the aimed object or its **main sprite** changes, or an action finishes (`interact/InteractActions.java:42-68`); overlay-only changes don't, so labels can go stale. Not while a placement cursor or the real menu is open.
- The menu is flattened into Viewpoint's list, run with F. Kept: options whose `target` or `param1..10` (or a plain table among them, one level deep) is the aimed object (`whose`, :82-98). Options naming only another IsoObject or a vehicle are dropped; options naming no object survive only inside a submenu that has an owned entry. **Tooltips are dropped**; `notAvailable` greys. Walk-to, sit, grab, debug and `ISVehicleMenu` functions are skipped.
- Vehicles: `harvestVehicle` (:318-338) calls `ISVehicleMenu.showRadialMenuOutside` with `getPlayerRadialMenu` replaced by a recorder whose `isEmpty()` always returns true (:293). World-menu options found with `IsoObjectPicker:PickVehicle` are lost.

**Cursor mode** (middle mouse): only the 3D hit **point** matters (`interact/MouseTargets.java:133-254`): characters near it, then an N/W edge owner within 0.08 of an edge, else, above the floor, the **topmost** non-floor object on that square; on the floor a ground item, corpse or the floor tile. So an invisible object is pickable if something else on its square is hit, and on a shared square the last object always wins. `IsoObjectPicker` methods return what was picked (`Hooks.java:141-182`) and the real vanilla menu shows, with tooltips. `ISCoordConversion.ToWorld` is wrapped to the 3D hit (`Viewpoint_Mouse.lua:11-24`), so the right-click square is the hit square.

Placement is not supported in 3D: `IsoCell.render` and `IsoCursor.render` are skipped, and the placed square comes from the isometric unprojection (`UIManager.getPickedTile`). `IsoObject.setHighlighted` is never read; `isoToScreenX/Y` are unpatched.

## Lights, weather, UI

- Lamppost and room lights become per-tile flood light and, for the 48 nearest within 24 tiles, per-pixel lights (`light/LightSources.java:45-63`, `light/Lights.java`). Radius capped at 20 (`SourceRegister.java:31`). Each colour channel is doubled and clamped (`LightSources.java:88`). On/off follows vanilla `active`; `Patch_SwitchPower` caches `hasElectricityAround` 250 ms with 3D on (`game/LightCheck.java:40-79`).
- Vehicle headlights are spot lights from `VehicleLight` parts. `setWindowLightsOn` only makes the glass glow.
- No surface snow of its own: vanilla snow decals on exterior floors, snow sprite variants on unbound objects. Bound models ignore snow sprites.
- Re-projected UI: halo notes, chat, radio text, player 0's progress bar (`game/WorldText.java`, `game/ProgressBar.java`). Screen-space windows are unaffected.
- SP loot rolls for unexplored containers are deferred, even with 3D off (`game/LootRolls.java:26`).

## What it means for this mod

### Drawn today

| Thing | Under Viewpoint, unchanged | Why |
|---|---|---|
| Battery boxes, racks, banks; ground racks; wall panels; gas heater; digesters; gasifiers; crate; garden light; failsafe; cell charger | Invisible, with their overlays | No `"game"` geometry, no edge flags: EMPTY |
| Flat panel (`RenderLayer=Floor`) | Flat in the floor with cracks and snow; may vanish with `floors.baked` off [INFERENCE] | Floor path |
| Wind chargers | Drawn and turning within 5-6 chunks, invisible beyond; ⅓-storey pick box | Sprite models |
| Gas kit and pipes on vanilla generators | Painted onto the generator's shape; dropped when sour_kisel binds the generator | Overlay rules |
| Ground items, the arrow-board trailer, garden lights' and trailer's lights, bank-powered lamps, halo notes, our windows | Work [INFERENCE for trailer parts] | Vanilla paths Viewpoint reuses |
| Status window's source highlight | Not drawn | `setHighlighted` unread |

Sprites (from `SpriteTiles.lua`, generated by `tools/make_tiles.py`): 908 cells, 464 in `renewable_energy_01` and 444 in `_02`. 129 tiles have properties, all in `_01`: 121 placed plus 8 legacy save-compat tiles (`fixedTiles`), which need their own binds to the twin's model. 779 overlays: 335 in `_01`, 444 in `_02` (bank fill: 552 battery, 60 meter; 42 cracks, 21 homemade modules, 9 snow, 12 gas holders, 6 scrubbers, 3 sour foam, 2 crate, 13 gas kits, 52 generator pipe halves, 3 glow, 4 gasifier pipes). 62 wind tiles are sprite models (432 `spriteModel` entries), leaving **846 bindable**. Mesh count: 838 pre-transformed, or about 26 placed + 80-120 overlay meshes with `degrees`/offset reuse (kit and pipe reuse is limited by per-body routing).

Change rates: cf_commonlib's `Tiles.showOverlays` returns early when a kind's list is unchanged, else removes and re-adds every sprite of that kind (a meter step on a 16-battery bank: about 17 removes and 17 adds, coalesced into one rebuild per frame). Banks update once per `BankSystem` pass, every ten game minutes by default (hourly with `ChargeFreq`), changing only when charge crosses 0.10/0.35/0.65/0.95 or a battery is added or removed: a handful of steps a day, worst case one per bank per pass, since there's no hysteresis. All banks run in one tick, so at worst one burst per 8×8 level per pass. Snow, cracks, digester holders, gas kits and lit states change on weather, jobs or feeding. Wind chargers invalidate on start/stop, break and tile change; the first tick of a newly tracked charger already invalidates (`client/RenewableEnergy/Wind/WindSpin.lua:63-68`), except while paused.

### Menus

- Our options pass the object as param1 or param3 (`JobOptions.add`), and `whose` matches before it sees a second IsoObject such as a bank passed as `with`, so look mode keeps them. All our no-argument refusals (`Needs.refuse(menu:addOption(label))`, e.g. `BankMenu.lua:61-62`, `SourceMenu.lua:144-146`) sit in submenus with owned options: they survive greyed, without reasons. Every greyed `JobOptions.add` option explains itself only in its tooltip.
- `JobOptions.findClicked` scans the square, so aiming at another object there builds options naming ours, which are dropped: a failsafe on a generator's square, or the unwired half of a wired treadmill, where `SourceMenu` builds around `Treadmill.wiredHalf` [INFERENCE].
- Lost in look mode: Seal/Reglaze Panel, Repair Frame, Attach/Detach Solar Maintainer (`UI/VehicleMenu.lua:65-84`, `PickVehicle` and mouse coordinates), and **the trailer's radial slices**: `UI/BatteryBoxLid.lua:90-91` returns early on `menu:isEmpty()`, which Viewpoint's recorder always answers true, so lamp switch, Cut Padlock and lid renames vanish.
- No `sendClientCommand`, `playSound` or `triggerEvent` in `UI/*Menu.lua` or `JobOptions.lua`, which matters because harvest runs hooks unseen and often. `Jobs.verdict` not audited.
- The pre-fill hook in `!_RenewableEnergy_ContextMenu.lua` still runs, so banks keep hiding vanilla's generator menu.

### Placement

All placement needs the isometric view. ISMoveableCursor: flat, wall, rack, failsafe, charger, garden light, 6 storage tiers (rotated), heater, crate (generic), plus our pick-up/rotate/scrap overrides and info-panel refusals (`shared/RenewableEnergy/Moveables/Moveables.lua:89-283`). Build-entity cursor: 26 entities (digesters, gasifiers face S; 17 wind). No custom cursors. Gas kits, pipes, treadmill wiring, upgrades and world spawns need no cursor.

### Requirements found so far

1. A model pack generated by `art/models/make.sh` from the same Blender scenes as the tiles (never hand-edited): OBJ + MTL + PNG per model, a manifest, and a client Lua file registering it when `Viewpoint.ModelPacks` exists, under `common/media/viewpoint/` [proposed]. Per-sprite export: build the tile's non-holdout layers and bake with `models.build_baked(…, to_ground=False)`; 1 m = 1 tile and storey 2.44949 already match; negate Y (Blender +Y north) and reverse faces. No OBJ writer exists yet.
2. Binds for every placed sprite and state (lit/off as different baked colours, since emission is ignored; digester tiers and barrels; blade materials; legacy tiles), one line per facing.
3. Binds for every overlay that should show on a bound object, each in its base's frame. Crack boxes (0.0008 m) would z-fight as separate meshes; the dome's faded earth bank loses its alpha.
4. No bind on wind-charger tiles (it would replace the sprite model).
5. Static checks: every placed or overlaid sprite has a bind; every bind's model is declared and exists; every OBJ has `mtllib` and `map_Kd`; PNG within 2040².
6. Fix or document the trailer radial loss; player guide: placement in iso view, cursor mode for vehicle options and tooltips.

## pz3d, for comparison

- Format: a mod with `require=\pz3d` ships `common/media/pz3d/assets/assets.json` (`"pz3d:assets/1"`) and per-asset folders; no Lua call. Bindings per exact sprite name with `position`, `rotation` (deg, XYZ) and per-axis `scale`; OBJ + MTL with `map_Kd` PNG, or a bare `Kd` colour. Corner-origin tile frame, metres = tiles, Z up.
- One export can serve both: sour_kisel's generator OBJ and PNG are byte-identical in both packs. Viewpoint `x,y,z` = pz3d `position` − (0.5, 0.5, 0); yaw has the same sign. Export tile-centred OBJs to Viewpoint's stricter rules and generate two manifests.
- Menus: RMB calls `createMenu(playerNum, {object}, -10000, -10000)` (`PZ3D.lua:305-313`), one object like Viewpoint, but the real menu with no option filter. Vehicles use native `ISVehicleMenu` and the radial. Build cursors and moveables get 3D placement (`PZ3DPlacement.lua:20-33, 159-188`).
- Platforms: Windows and Linux; macOS effectively unsupported. Experimental MP; clients can join servers without it. `versionMin=versionMax=42.21.0`, `ZBVersionMin=2.3.4`. Updated near-daily.
- Unknown (no licence, not decompiled): how an unbound modded tile renders, whether overlays draw on a bound model, whether `assets.json` auto-applies without the Assets Manager, axis directions, texture limits, sidedness, emission.

## Open questions for the plan

**Answered**
- Do overlays show on a sprite-model object? No, in either view (`Models.java:143-170`, `IsoObject.java:3538-3586`).
- Can a mod's own tile geometry reach Viewpoint? Not directly; only via `"game"` or the assignment map (routes A, B).
- Does Lua see `TileGeometryManager`? Yes (`LuaManager$Exposer.java:1678, 1681`).
- Is `degrees` clockwise from above? Yes (`Cook.java:203-205`, `pack_model.glsl`).
- Does sour_kisel export pre-transformed? Mostly not; 6,000+ binds use `degrees` or offsets.
- Does our gas kit fit the 3D generators? Frame and inverter within 5 cm; old 15-16 cm off; pipes clear.
- Is the trailer radial kept? No (`Viewpoint_Interact.lua:293`, `BatteryBoxLid.lua:90`).
- Is a fresh wind charger invalidated? Yes (`WindSpin.lua:63-68`).
- How often do bank overlays change? At most once per bank per ten-minute pass; usually a few times a day.
- Does Viewpoint touch MP sync? No; per client, no commands.
- Can the Mac patch be used? No; it downgrades to 0.1.6 and lacks permission.

**Needs an in-game test on Windows/Linux**
1. Whether route A or B reaches Viewpoint (Kahlua passing the `ArrayList`, beating the mesh cache, surviving re-inits) and how a sprite texture looks on box geometry.
2. Whether a bank's meter step causes visible crossfade or game-thread hitches, inside and outside the at-once ring.
3. Whether our kit overlays reach `PackGather.part` on a pack-bound generator, where the 3D generator sits per facing against its 2D sprite, how an unbound vanilla generator draws, and whether 1-5 cm gaps show in first person.
4. Blender OBJ export with Y negated landing correctly in the tile.
5. Trailer slices and vehicle options in look mode; what `PickVehicle` returns with the parked mouse.
6. Lost options when aiming at a failsafe on a generator or the unwired treadmill half; cursor-mode picking on shared squares and invisible targets.
7. How a sprite-model object first appears after placement; spinning chargers and cut-in flicker.
8. Crack z-fighting; the dome bank without alpha; flat panel with `floors.baked` off.
9. Whether one PNG shared by many models loads once (decides palette vs per-model bake).
10. Stable last-registered-wins between our manifest and sour_kisel's across re-registration.
11. Placement and cursor refusals after toggling 3D off and on; whether harvest pauses when the game is paused.
12. Vehicle part `setModelVisible` (trailer parts); Viewpoint on a server that lacks it.
13. pz3d: unbound modded tiles, overlays on bound models, auto-apply, axes and texture limits.

**Needs a decision**
- Scope: placed tiles only (objects visible, state not) or full overlays (846 binds). The meter and battery fill are how players read a bank.
- Route: pack (6 chunks, overlays, detailed), geometry route A or B (every distance, crude, hack), or both.
- Texture: per-model bake (keeps noise detail) or a shared palette (tiny, PSR style; loses detail).
- Generators: one manifest with a compromise, or a second manifest for sour_kisel's pack.
- pz3d: support it with a second manifest from the same export, or not.
- Testing: borrow a Windows/Linux machine, add a Java-agent and extra-mods option to the harness there, or ship static checks only.
