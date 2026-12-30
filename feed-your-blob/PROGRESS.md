# Progress

Working through `prompts/` one at a time until **2pm America/Chicago, Wednesday 2026-12-30** (20:00 UTC).
Roblox Studio is not available on the build machine, so "tested" means tested in the fake engine in `tests/engine`, or by rendering in Blender. Nothing here has been played in Studio yet.

| # | Prompt | Status | How it was tested |
|---|---|---|---|
| 01 | Foundation | Done | 8 tests, plus 11 deliberate breaks across 01 and 02, all caught |
| 02 | Game math | Done | 14 tests, 240 simulated players |
| 03 | Blob model | Done | Rendered and reviewed over 6 rounds, blink test, FBX re-imported and measured, 3 export tests |
| 04 | Food models | Done | Reviewed front, back and at 64 pixels over 6 rounds; 2 new tests on size and weight |
| 05 | Getting models into Roblox | Done, not yet opened in Studio | 15 tests, every triangle compared with the Blender export, 16 deliberate breaks all caught |
| 06 | Saving | Done, not yet run on real Roblox | 30 tests (crashes, two servers, outages, damaged saves, purchases, shutdown), about 28 deliberate breaks caught |
| 07 | Core loop | Done on the server; nothing to see yet | 29 tests with R6 and R15 bodies, 7 kinds of cheating, 6 bots making real trips for 10 minutes, 31 deliberate breaks |
| 08 | Controls and HUD | Done, drawn on 6 kinds of screen; not yet tried in Studio | 23 tests with real clients (lag, lost messages, players leaving, over 20 screen sizes), pictures made from the real code, 32 deliberate breaks |
| 09 | The giant's brain | Done, tuned with pretend players only; real people have not tried it | 31 tests (dodging on every floor with R6 and R15 bodies and lag, liars, leaving mid-slam, whole servers of pretend players), 47 deliberate breaks: 39 caught, 6 more after new tests, 2 were useless code that was deleted |
| 10 | The giant's body | Done, not yet seen in Studio or on a real phone | Reviewed over 4 rounds of renders, from player height in every room; 13 tests (moods, hand on time with up to 0.4 s of lag, never jumps, blocks fit his body, nothing piles up), 34 deliberate breaks: 28 caught, 5 more after new tests, 1 is caught by the tests of prompt 09 |
| 11 | Kitchen | Done, not yet seen in Studio or on a real phone | 19 pieces, 29,966 triangles. Reviewed over 4 rounds of renders from player height in 12 places; 13 tests measure the real meshes against what players stand on (4,300 places to stand, every wall and side, big avatars, every food spot), 40 deliberate breaks: 37 caught, 2 more after new tests, 1 changed nothing |
| 12 | Props, hiding spots, pens | Done, not yet seen in Studio or on a real phone | Reviewed over 4 rounds of renders, from player height at every hiding spot (outside and inside), the pens and the door; 22 tests measure cups, pens and yard against what players bump into, and play with pots, names, trophies and fences; 45 deliberate breaks: 37 caught, 7 more after new tests, 1 changed nothing |
| 13 | Progression | Done, not yet seen in Studio; the balance is only tested with pretend players | 35 new tests with the real buttons (from nothing to a second blob and back the next day, cheating, lag, lost messages, crashes, practice mode, every window on 7 kinds of screen), 60 pretend players for 6 blobs each, pictures of every window and of the show over 3 rounds; 53 deliberate breaks: 46 caught, 2 more after new tests, 4 showed useless lines that were deleted, 1 changed nothing |
| 14 | Shop | Done, closed until you create the items (see `docs/SHOP-GUIDE.md`); not yet tried in Studio, where purchases can be tested for free | 33 new tests (the same receipt many times, leaving or crashing at any moment of a purchase, save failures, practice mode, two buyers at once, late answers from Roblox, every hat on every form, the whole window by thumb and gamepad), pictures of both pages on 4 screens over 2 rounds, 5 new Blender models; 57 deliberate breaks: 54 caught, 2 more after new tests, 1 showed a useless line that was deleted |
| 15 | First 5 minutes | Done, not yet seen in Studio, and only tried by pretend kids | A pretend new player who only follows the arrows and presses what lights up: first bite after about 17 seconds, countertop after about 75, first food from it after about 105. Real kids will be slower. 27 new tests with the real buttons (steps mixed up, leaving at every step and coming back, two new players at once, lag, a stolen fry, the giant waking up in the middle, players from before the guide, people who asked for less motion). Pictures of every step on a small phone and a laptop, fixed over 4 rounds. 42 things broken on purpose: 38 caught at once, 3 after better tests, 1 showed a line nobody needed |
| 16 | Game feel | Done, but **nobody has heard or felt it yet**: the sounds are quiet until you upload them (see `docs/SOUND-GUIDE.md`), and buzzing needs a real phone | 23 own sounds made by script, checked by numbers and by the shape of their waves, not by ear. 36 new tests (every event plays its sound once, 200 events in one second, no sound numbers, no motor, Reduce Motion, somebody leaving mid-feast, work per frame with six players), pictures of 7 moments on a small phone and a laptop over 3 rounds; 59 deliberate breaks: 48 caught, 11 more after better tests |
| 17 | Bug hunt | Done in the fake engine. Real players will still find things | `lune run tools/soak [minutes] [seed] [cheaters]` plays a messy evening: up to six people with real screens who join, leave, mash, buy, die, break out and turn their phones, with lag, lost messages and a moody save service, plus cheaters who send nonsense and teleport. A second set of books checks growth, coins, food, purchases and saves after every moment, and every screen against the server. Almost 3 hours of play after the fixes: the only complaints left were mistakes in the checker itself. Every file was read once more. 5 bugs found and fixed (list below), 7 new tests, 27 things broken on purpose: 25 caught by the new tests (8 of them only after the tests got better), 1 only by an older test, 1 by none, because a second safety net does the same job |
| 18 | Polish loop | One short round (15 minutes), not the full loop | All 22 small phone pictures and 18 of 22 laptop pictures were drawn again and looked at (not drawn: the laptop menu, shop, upgrades and "ready" windows; drawing took too long). One thing changed: SNEAK and RUN were gray, exactly like the GRAB button when there is nothing to grab, so they looked switched off. They are dark now, and light up when on. The picture tool waits until a camera show is over, and must not run at the same moment as `tools/check.sh` starts, because that rewrites files. |

## Facts worth remembering
- Tools: `tools/setup.sh` installs, `tools/check.sh` must pass before anything is called done.
- Blender 5.3.1 runs headless. Only the Cycles engine can render here (no GPU).
- First breakout in simulation, using trip lengths measured on the real map: high skill 39 min, average 52, low 78. How much people stop and sneak is still a guess.
- FBX is the import format: the importer puts named MeshParts straight inside one Model.
- `AssetService:CreateMeshPartAsync` can build a MeshPart from an `EditableMesh` at runtime. Published games need "Allow Mesh / Image APIs" switched on, so imported assets stay the main path.
- **Changed from DESIGN:** color is painted on the mesh (vertex colors) instead of using a palette texture. Roblox's docs recommend it for stylized games, and it means no texture uploads.
- Part origins are pivots. `art/out/*.json` holds each part's offset and center, so the loader never relies on where the importer put things.
- Models: `Shared.Models.build(name)` returns a rig with `place`, `turn`, `stretchPart`, `tint`, `destroy`. The first build of a model may yield.
- **Visuals are built on each player's device, never on the server.** Roblox does not send runtime meshes to players; they would see a checkerboard. The server only owns invisible collision parts and state.
- `art/encode.py` (run by `tools/check.sh`) packs `art/out/*.json` into `src/shared/MeshData`. Each piece must stay under 190,000 characters.
- Phones have a strict memory budget for runtime meshes, so each one is converted and released right after building.
- **Map:** everything is placed from `LayoutConfig` (picture: `art/previews/map.png`, redraw with `python3 tools/draw-map.py`). The Blender kitchen must match it, not the other way around.
- **Changed from DESIGN:** the counter is 56 studs high (not 90) and the table 64, so a trip takes about a minute. Players climb a ramp, and hop down to escape.
- **Server code:** `Services/Actors` (per-visit state and cheat checks), `CarryService`, `BlobService`, `FoodService`, `PenService`, `MapService`, `Broadcast` (all messages out), `RequestService` (all messages in). Hooks for later: `CarryService.dropped`, `CarryService.grabbed`, `BlobService.sizedUp`, `PenService.characterReady`.
- **Messages** are listed in `Shared/Remotes.luau`. The client must send `Hello` once it is listening. Food spots and foods are numbers: places in `LayoutConfig.Spots` and `FoodConfig.List`.
- Coins on screen count up by themselves from `Me.Coins` and `Me.Income`; the server corrects them every 15 seconds.
- `Refused` is normal when someone else grabbed first (`Gone`). The client should put the food back quietly.
- **Client code:** `State` (what the server said), `Actions` (what we want, shown before the server answers), `Interaction` (what the big button would do), `Views/*` (food, trail, blobs) and `Hud/*`. Models come from `Views/Pool`, which reuses them. Looks and timing are in `ClientConfig`.
- `Hud.pop("text")` shows a short message. The noise meter follows `State.noise` and `State.giant` by itself.
- **The giant:** `NoiseService` listens (what the server sees counts, not what players claim), `GiantService` decides. `Logic/Slam.reaches` is the one rule for who is in danger, used by the server and the screen. Hooks for the shop: `GiantService.lullaby(seconds, by)`, `canWake()`, `wake(by)`. Signals: `woke`, `slept`, `slammed`, `caught`.
- **Changed from DESIGN:** the warning lasts 2.2 seconds with a 12 stud circle (10.5 really hits), not 1.5 seconds and 14, because nobody could walk out of that in time with lag. He aims ahead of people who are moving, so "STOP!" and "MOVE!" on screen are always enough to be safe. He slams every 3 seconds.
- **Changed from DESIGN:** noise is divided a little when more players are inside, he stirs at 60, and he calms down fast (5 per second) while everyone is quiet. With DESIGN's numbers six people walking woke him every half minute.
- How often he wakes per 10 minutes, with pretend players: careful groups 0, one careless player about 6, a mixed server about 4, six careless players about 12. `lune run tools/giant-sim` prints the table; try other numbers with `lune run tools/giant-sim 16 Noise.GroupEase=0.4`.
- **The giant's looks:** `art/giant.py` builds him in pieces, `Views/GiantBody` moves them (breathing, face, eyes, arm), `Views/GiantView` does the warning circle, dust and danger. His face for each mood is in `ClientConfig.Giant.Moods`. `GiantBody.plan` picks a side for the arm when something is overhead.
- He is 34,758 triangles with both arms, on screen whenever you are near the house. Check the frame rate on a real phone. The heaviest single piece is his head (about 5,000).
- His sleeve can pass through the table top when he reaches the far middle underneath it. It lasts under two seconds.
- A `Modeled` solid in `LayoutConfig` has its Blender model in the game, so its block is invisible.
- **The kitchen:** `art/kitchen.py` builds it from `LayoutConfig`, so moving something there and running the script moves the art too. `Views/KitchenView` draws it, nearest pieces first. After changing the layout, run `python3 art/kitchen.py` and `tools/check.sh`: spec 11 fails wherever art and collision disagree.
- **Camera:** Roblox's camera ignores invisible blocks, so `KitchenView` hides a plain solid block (a "core") inside every wall and piece of furniture. The cores are also what slow phones show in the first moments, and what is left if meshes are not allowed.
- **Light:** `Views/Light` sets a bright warm day from `ClientConfig.Light`, and finds the sun's place by asking Roblox, because the formula is not public. The room has no ceiling, only beams, so sunlight and the camera both have space. Walls cast no shadows.
- **Changed from DESIGN:** players come in through a cat flap in the giant's front door, climb his ruler to the counter and his cutting board to the table. They enter the fridge through a gnawed hole in its side, because a fridge without a side looked broken.
- The kitchen and the giant together are about 65,000 triangles in 26 or so pieces, all in view from the door. This is the first thing to check on a cheap phone.
- **Only Studio can tell:** the exact brightness. If it looks too bright or too dark, change `ClientConfig.Light.Settings`.
- `Views/Shake` jolts the camera, never the avatar, and is off for people who turned on Reduce Motion.
- **Hiding spots:** `LayoutConfig.Hideouts` says where and which look, `hideoutWalls` is the solid part, `isHidden` is the rule the server uses. `Views/HideoutView` draws them. While you hide, your own cup is see-through, only on your screen, and "SAFE!" shows while he is awake.
- **Pots:** walk or run into a little pot and it clangs for 20 noise (`Services/PotService`, `GameConfig.Pots`). Sneaking past is safe. It gets up after 20 seconds. `PotService.knocked` is the hook for sounds.
- **Pens:** `LayoutConfig.penBlocks`, `penSign` and `penTrophy` say where things are; `Views/PenView` draws them from `State.pens`. The fence follows `Upgrades.BiggerPen` (0 to 3) and up to five trophies turn gold from `Trophies`. After changing either on the server, call `Broadcast.pen(actor)`. Your own pen has a sign "YOUR BLOB", a bouncing arrow, and arrows on the path: toward the blob with food, toward the house without.
- Things that only stand there are in `LayoutConfig.Props`; `KitchenView` draws them too. `art/props.py` and `art/yard.py` make the models.
- Everything outside is about 58,000 triangles if all six pens have the fanciest fences. Only part of it is in view at once. Check the frame rate on a real phone, standing with the back to the fence.
- `tests/engine/measure.luau` shoots rays at the real models. Use it whenever something new gets solid.
- `LayoutConfig.groundUnder`, `walkFrom` and `isCovered` answer where the floor is.
- Carried food follows in a formation to the sides and low down (`ClientConfig.Carry.Places`), so it never blocks the camera.
- `tools/pictures.sh` plays scenes with the real code and draws what players would see. Look at them after every visual change; they caught upside-down pizza that no test noticed.
- `tests/engine/play.luau` has shortcuts for tests that play the game with real clients. `tools/test.sh [filter]` runs the spec files side by side. `tests/engine/soak.luau` plays a whole messy evening; run `tools/soak` after every big change.
- **Only Studio can tell:** whether the food pictures in the carry slots draw correctly, how Roblox's own emoji look, and how the touch buttons feel in the hand.
- **Upgrades:** `Services/UpgradeService.buy(actor, upgrade, level)`. The player asks for the level it should become, so double taps never pay twice. On screen: `Actions.buy`, `canBuy`, and `purse()` (coins minus what is being bought right now).
- **Breaking out:** `BlobService.breakOut(actor)`, near the pen with empty hands (food still in hand would make the new blob huge at once). `BlobService.brokeOut` is the hook. The show is `Views/BreakOutView`, about 5 seconds; `Views/Cutscene.play` borrows the camera and always gives it back. Use it for the countertop pan in prompt 15.
- **Time away:** `Services/AwayService` pays once when a save opens, from Roblox's clock. Coins and "last seen" are in the same save, so a crash can neither lose nor double it.
- **Windows:** `Hud/Windows` shows one at a time. A new one is a function that builds its inside and returns `title`, `update`, `focus`; add it in `Hud/init` and, if it needs a button, in `Hud/Menu` (all three places are taken). They close by themselves when the hand is coming. `Hud/Picture` makes 3D pictures of any model.
- Keys: U upgrades, B book, P shop. Gamepad: Y upgrades, up on the pad for the book, down for the shop, B closes.
- **Changed from DESIGN:** the last soft shoes cost 750,000 (not 175,000) and the last pen 1,000,000 (not 100,000). With DESIGN's prices everything was bought after 57 minutes and coins were useless from the second blob on. Now it takes about 160 minutes, almost four blobs.
- **Balance with pretend players** (`lune run tests/run.luau 02-` prints it): 4 upgrades in the first 10 minutes, never more than about 6 minutes without one in the first half hour, first breakout at 52 to 55 minutes, later ones about 43.
- **What is left when everything is bought:** more trophies (the pen shows five, the number on screen keeps counting) and the book. Players who eat whatever they find always end with a Frost or Gold Blob. Plain, Toxic and Fire only come on purpose, by leaving other special food alone; that takes no extra time. Coins have no use anymore at that point: see "Later".
- **Shop:** everything for sale is in `Config/ShopConfig`; an item with `RobloxId = 0` is hidden, and without any there is no shop button. `Services/ShopService` is the only place that gives anything. Lullabies and wake-ups become `Owed` in the save first, then wait in line until they are worth it. The window is `Hud/Windows/ShopWindow` (P, or down on the pad).
- **Passes:** `actor.Owned.DoubleCoins` and so on; `nil` means Roblox did not answer yet. Roblox's own memory lags after a purchase, so the "window closed" message counts at once. A cheater can fake that message, but only for themselves and only until they leave.
- **Hats and skins** sit on the blob only (`BlobView`, `Extras`). `BlobConfig.Forms[].HatUp` lifts hats above flames, crystals and the crown. `ShopService.sold` is the hook for counting sales.
- **Roblox's rules:** no random paid items, no trading and no ads, so there is nothing to ask `PolicyService`.
- **New players:** `data.Tutorial` counts the steps in `GameConfig.Tutorial.Steps`, once in a lifetime and only up (`Services/TutorialService`). The guide is on until the first food from the countertop. Whoever played before there was a guide never sees it.
- **The guide:** `client/Guide` decides (fry, home, countertop food), `Views/GuideView` draws the arrow, the floor arrows and the two camera moments (hello and countertop), `Hud/Pointer` is the hand. All numbers are in `ClientConfig.Guide`. There is no text to read anywhere.
- **Finding the way:** `Logic/Route.find(from, to)` gives corners around walls, furniture, pots and pens. New furniture in `LayoutConfig` is avoided by itself. The countertop only knows one lane along its front edge.
- **Shows:** while `Cutscene.eye` is set, the HUD hides. A shot can end early by returning `true` as its second value, like the hello does when somebody runs off.
- **Numbers for the owner:** `Services/Analytics` is the only place that talks to Roblox's dashboard: the steps of a new player, SizeUp, BrokeOut, GiantWoke, ShopOpened, Sold, and coins in and out. Nothing about who the player is. Roblox does not record any of it from Studio, so the first numbers appear in the Creator Dashboard after publishing.
- **Saving:** `require(Server.Data)` gives `get`, `isSaving`, `onReady`, `onLeaving`, `save`, `grantPurchase`. Fields live in `Server/Data/Schema.luau`; a new field only needs a rule there.
- Wrote our own save layer instead of using ProfileStore (DESIGN's first choice), because GitHub downloads are blocked on the build machine.
- The player's `SaveStatus` attribute is `Loading`, `Ready` or `Practice`. `SaveProblem` says why (`offline`, `locked`, `newer`, `damaged`). The screen from prompt 08 must show both.
- Studio playtests use a separate store (`Players_Studio`), so they can never damage live saves.
- After a server crash a player waits under a minute for their save. Everything since the last autosave (20 seconds) is lost.
- `grantPurchase` must be the only way Robux purchases are given (prompt 14).
- Eyelids: rest at 0, half shut near 60, fully closed at 128 degrees around X (Blender axes).
- Blob add-ons are over DESIGN's 500 triangles (1,280 to 3,760). At most 6 blobs exist per server, so the whole set stays under 60,000.
- Foods are 674 to 1,848 triangles, over DESIGN's 1,200 cap. About 24 are near a player at once, roughly 34,000 triangles. Check this on a real phone.
- FoodConfig `Lean` and `Roll` tip food toward the player. Models themselves lie naturally.
- `python3 art/<file>.py --quick` renders small and fast; `--no-render` only exports.
- Bug found and fixed: concave faces were triangulated with stale normals. The kit now fails if a face is split wrongly.
- Config is read by the Blender scripts through `tools/dump-config.luau`. Never retype a number in Python.

- **Sounds:** `audio/make.py` makes all 23 files. `SoundConfig` has one line per sound; without a number it is quiet or uses a sound that is part of Roblox. `Feel/init` connects what happens to `Feel/Sounds`, `Feel/Music` and `Feel/Buzz`. At most 12 effects at once; warnings always get through. The giant has no footsteps because he never leaves his chair.
- **Bounces:** `Ui.bouncy(object).push(1.2)` makes anything on the screen jump and settle. Bounce words, not whole boxes, where a neighbor is close.
- **Work per frame** (how many things change on one phone, six players with big blobs, `lune run tools/budget 20` lists them): by the blobs 182 before, 103 now; in the kitchen 203, now 75; on the countertop 95, now 69; giant awake 203, now 76. Things behind the camera move four times a second instead of sixty (`Views/Sight`). This counts work, not frame rate: only a real cheap phone can tell that.
- While he is awake, a green arrow stands over the nearest hiding spot, and the guide's own arrows step aside.

- **Bugs the big hunt found** (all fixed; the tests for the first four fail on the old code, the fifth was found by reading):
  1. When someone joined while you were upstairs in the kitchen, their blob stood in the middle of the kitchen floor on your screen until you walked home. The same went for new hats and skins.
  2. When the first person in line for a paid lullaby or wake-up left at the wrong moment, the next one's place in line got lost. They had to rejoin to get what they paid for.
  3. While the game was loading, the giant's head, arms and belly lay in a pile in the middle of the kitchen until all pieces were ready.
  4. Food floated in the air by itself when its owner's avatar was too far away to be loaded (small phones).
  5. Tears and thought bubbles could show up in the wrong place for a moment.

## The user must do these in Studio
- To test saving in Studio: publish the place, then turn on **Enable Studio Access to API Services** in Experience Settings > Security. Without it the game still runs, with an unsaved practice blob.
- Follow `docs/IMPORT-GUIDE.md`. One pasted line turns all packed models into permanent assets.
- Set the place's **maximum players to 6**. There is one pen per player, so anyone extra is turned away. The game warns in the Output window if this is wrong.
- Avatar Settings: preset **Player Choice**, and avatar type **R15 and R6**, so nobody's avatar is changed. Scripts cannot set this.
- To hear the game: upload the 23 files in `audio/out` and paste their numbers. `docs/SOUND-GUIDE.md` shows how.
- To sell things: create 8 passes and 2 developer products and paste their numbers into `ShopConfig`. `docs/SHOP-GUIDE.md` lists every name and price. Until then the shop is hidden and the rest of the game works.

## Known problems
- The packed models and the installer follow Roblox's docs, but have only run in the fake engine. They are the first thing to check in Studio. If they fail, importing the FBX files by hand is the backup.

## Later (ideas that are not in DESIGN, on purpose not built)
- Something to spend coins on forever, once every upgrade is bought: decorations for the pen, or treats that make the blob grow faster for a while. This is the first thing to add if players come back for a second day.
- A list of the best blob raisers (most trophies), in the yard.
- A reward for a full blob book.
- Buttons for music, sound and buzzing. Roblox's own menu has a volume slider, so for now that is enough.
