# ROT RUSH

A Roblox game. Silly characters ride a conveyor belt. Buy them, let them earn cash in your base, steal from
other players, slap thieves, and rebirth for bigger bonuses.

![The 16 characters](docs/characters.png)

## Open it in Roblox Studio

1. Install Roblox Studio and sign in.
2. Double-click `RotRush.rbxlx`, or in Studio use **File > Open from File**.
3. Press **Play** (F5). The map is built when the game starts, so it is normal for the place to look empty while editing.

If `RotRush.rbxlx` is missing, make it with `python3 tools/build_place.py`.

## Controls

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Buy from the belt, steal from a base | hold **E** | hold **X** |
| Sell your own character | hold **F** | hold **Y** |
| Slap | **Q** or the on-screen button | **R2** |

Stand on the green pad to collect cash and on the red pad to raise your shield.

## Test with 2 players

Stealing and slapping need two players. In Studio open the **Test** tab, find **Clients and Servers**, choose
**Local Server** and **2 Players**, then press **Start**. Studio opens one window for the server and one for each player.
Press **Cleanup** when you are done.

## Turn on saving

Saves do not work in Studio until you do this. Without it the game still runs, but progress is lost when you stop.

1. Publish the game once (see below).
2. In Studio open **Game Settings > Security**.
3. Turn on **Enable Studio Access to API Services** and save.

This lets Studio change the real saves of your live game, so be careful once people are playing.

## Add Blender models

Characters are built from simple parts. To replace one with your own model:

1. Export the character from Blender as `.fbx`. To make all 16 with the included script, install Blender and run
   `blender -b --python blender/build_brainrots.py -- --out build/models`.
2. In Studio, use **Import 3D** on the **Avatar** tab. Set **Scale Unit** to **Stud** and turn **Merge Meshes** off.
3. Drag the imported model into **ReplicatedStorage > BrainrotModels**.
4. Rename it to the character's `id` from `src/shared/Characters.luau`, for example `Sockodile`. Capitals matter.

The game scales it and stands it on the ground for you. If it walks backwards, select it, add a number
attribute called `YawOffset` in the Properties window and set it to `180`. Models you add in Studio live only in the place file: running `build_place.py` again
overwrites `RotRush.rbxlx`, so save your version under another name.

## Publish

1. In Studio choose **File > Publish to Roblox** and pick a name.
2. In the game's settings on the Creator Dashboard, set the maximum number of players per server to **8**. There are 8 bases.
3. Make the game public when you are ready for others to join.

## Change the numbers

- `src/shared/Config.luau`: starting cash, belt speed, shield time, rebirth cost, luck, events.
- `src/shared/Characters.luau`: price and income of each character.

Edit the file, run `python3 tools/build_place.py`, and open the new `RotRush.rbxlx`. You can also edit
**ReplicatedStorage > Shared > Config** directly in Studio, but then your change is only in the place file.
If you use [Rojo](https://rojo.space), `default.project.json` is ready for it.

`python3 tests/economy_sim.py` shows how long players need to reach each goal with the current numbers.

## For developers

| Command | What it does |
| --- | --- |
| `python3 tools/build_place.py --check` | Checks that the place file matches `src/` |
| `cargo run --manifest-path tests/runner/Cargo.toml` | Compiles every script with the real Luau compiler and plays the server code through the tests |
| `python3 tests/interim/run.py` | The same tests without Rust. Needs `liblua5.4`. Less exact |
| `python3 -m unittest discover -s tests` | Tests the place builder |

The tests cover the server's rules, not how the game looks or feels. Play it in Studio before you publish.
