# DESIGN: Feed Your Blob! (Don't Wake the Giant)

You are building a complete Roblox game with me. You write the Luau code in Roblox Studio and make every 3D model in Blender. I will playtest and approve each phase.

**The game:** Players are tiny. They sneak into a sleeping giant's kitchen, steal food, and feed it to a pet blob. The blob grows, earns coins, and turns into a different form depending on what it eats. Too much noise wakes the giant.

**The loop (about 60 seconds):** sneak in, grab food, get out, feed the blob, watch it grow, buy an upgrade, go deeper.

---

## 1. Rules you must never break

### Player avatars: do not touch them
Players use exactly the avatar they joined with.

- In Avatar Settings, set avatar type, body scale, accessories, clothing, collision and animation to **Player Choice**, the option that changes nothing. If you cannot set this yourself, tell me exactly what to click.
- Never add a `StarterCharacter`, and never apply a `HumanoidDescription`.
- Never scale, recolor, hide, re-dress or ragdoll an avatar, or replace its animations.
- Never weld, attach or parent anything to an avatar. Carried food **floats behind the player** as a separate object that follows them.
- Support both R6 and R15. Only read `HumanoidRootPart` and `Humanoid`. Never depend on arms, legs or a body height.
- You may only change `Humanoid.WalkSpeed` (sneak, walk, sprint) and move the player with `Character:PivotTo()`.
- Players feel tiny because **the house is huge**, not because they were shrunk.
- Never make or edit an avatar, or avatar clothing or accessories, in Blender.

### 3D models: everything else comes from Blender
- Make every visible 3D object yourself in Blender: house, furniture, food, giant, hand, blobs, blob hats, pens, trophies, signs and props.
- Do not use Toolbox or Creator Store models, AI mesh generators, or visible stock Parts in the finished game.
- Allowed without Blender: invisible collision and trigger parts, lights, particles, sounds and 2D UI.
- Gray placeholder parts are fine while testing. Tag each one `Placeholder`. The finished game must contain **zero** of them.

### Code
- The server decides everything: coins, food, growth, noise, upgrades, purchases. The client only sends requests such as "grab this food". Check distance, cooldown, room unlock and free slots on every request.
- Put every tunable number in one `GameConfig` module. No magic numbers elsewhere.
- Use original names, art and sounds. Do not copy another game or brand.

### Honesty
- Never say something works unless you ran it. After each phase, list what you tested, what failed, and what you could not test.
- If a tool is missing or a step needs my hands, stop and give me short, exact steps. Do not fake it or skip it.

---

## 2. Phase 0: check the setup

1. List the tools you can use. You need Roblox Studio access and a way to run Python in Blender.
2. Tell me if either is missing and how to connect it.
3. Check the avatar settings from section 1.
4. **Scale test:** make a 10 x 10 x 10 cube in Blender, export it, import it to Studio, and confirm it measures 10 x 10 x 10 studs. Do not model anything else until this passes. Write down the export and import settings that worked, and use them every time.
5. Find out whether you can import mesh files into Studio yourself. If not, give me a numbered import list at the end of each art batch, with the file name and the folder it goes in.

---

## 3. Game design

### Map
- 6 players per server. One shared giant's kitchen in the middle, 6 identical blob pens outside it.
- Treat **1 real-life centimeter as about 1 stud**. A french fry is about 7 studs long, a pizza slice about 20, and a countertop about 90 high. An avatar is about 5 tall.
- Kitchen is about 260 x 200 studs. Keep the first food within 60 studs of the exit so early trips are quick.
- Climbing routes: open drawers as stairs, a hanging dish towel, stacked books, a spatula ramp. Keep required jumps under 5 studs high.
- Doorways at least 12 wide and 14 high so large avatars fit.
- Overturned cups and bowls are hiding spots from the giant's hand.

| Area | Unlocks at blob size | Growth per food |
|---|---|---|
| Kitchen floor | 1 | 3-5 |
| Countertop | 3 | 10-20 |
| Fridge | 5 | 40-80 |
| Giant's table | 8 | 150-400 |

### Food

| Food | Area | Growth | Heavy | Type |
|---|---|---|---|---|
| Crumb | Floor | 3 | | |
| French fry | Floor | 3 | | |
| Grape | Floor | 4 | | |
| Moldy cheese | Floor | 5 | | Toxic |
| Strawberry | Countertop | 10 | | |
| Cookie | Countertop | 12 | | |
| Chili pepper | Countertop | 14 | | Fire |
| Pizza slice | Countertop | 20 | Yes | |
| Cupcake | Fridge | 40 | | |
| Ice cream | Fridge | 55 | | Frost |
| Cake slice | Fridge | 70 | Yes | |
| Milk carton | Fridge | 80 | Yes | |
| Donut | Table | 150 | | |
| Burger | Table | 200 | Yes | |
| Roast chicken | Table | 300 | Yes | |
| Golden egg | Table | 400 | Yes | Gold (rare, about 5% of table spawns) |

Each food uses one carry slot. Heavy food slows the player by 25% and doubles their noise. Food respawns after 8-15 seconds. Each area always has enough food for 6 players.

### Noise and the giant
One shared meter, 0 to 100, shown to everyone. Only players inside the house make noise.

| Action | Noise |
|---|---|
| Sneak (speed 8) | 0 |
| Walk (speed 16) | +1 per second |
| Sprint (speed 26) | +4 per second |
| Drop food | +10 |
| Knock over a pot | +20 |
| Constant decay | -3 per second |

- **0-49, asleep:** snoring, chest rising and falling.
- **50-99, stirring:** snoring stops, one eye half opens, music gets tense.
- **100, awake for 15 seconds:** the giant **never leaves his chair**. Every 2.5 seconds his hand slams down on the loudest player inside.
- Show a growing shadow for 1.5 seconds before each slam. Hit radius is 14 studs. Hiding spots protect players.
- If hit: screen fades, the player returns to their pen, and they lose only the food they were carrying. No damage, no lost coins, no lost growth.
- After 15 seconds he sleeps, the meter resets to 0, and no noise counts for 20 seconds.

### Blob

| Size | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 |
|---|---|---|---|---|---|---|---|---|---|---|
| Total growth needed | 0 | 3 | 15 | 50 | 150 | 400 | 1,000 | 2,500 | 6,000 | 15,000 |
| Coins per second | 1 | 2 | 4 | 8 | 15 | 30 | 60 | 120 | 250 | 500 |

- Feeding must feel great: gulp sound, squash and stretch, particles, a floating "+20", and visible growth every time.
- **Forms:** track growth by food type. At each size-up from 5 to 10, the blob takes the form of the type it has eaten most of. No typed food means Plain.
- Form income: Plain x1, Toxic x1.1, Fire x1.25, Frost x1.5, Gold x2.
- **Breakout at size 10:** a short cutscene of the blob smashing out of its pen. The player keeps a trophy worth +25% income forever (each trophy adds 25%), records the form in the collection book, and starts a new size 1 blob. Coins and upgrades are kept.
- The collection book shows all 5 forms, with unfound ones as silhouettes.

### Upgrades (coins)

| Upgrade | Costs |
|---|---|
| Carry slots, 1 up to 6 | 100 / 750 / 5,000 / 30,000 / 150,000 |
| Soft shoes, 10% less noise per level | 200 / 1,000 / 6,000 / 35,000 / 750,000 |
| Bigger pen, offline time 1h to 2h / 4h / 8h | 2,000 / 20,000 / 1,000,000 |

Soft shoes are a stat only. Do not change the avatar's shoes. Offline earnings pay 50% of the normal rate.

### Robux shop

| Item | Kind | Price |
|---|---|---|
| Starter pack: 1,000 coins and a party hat **for the blob** | Game pass | 49 |
| +2 carry slots | Game pass | 199 |
| 2x coins | Game pass | 249 |
| Lullaby: giant sleeps for 60 seconds for the whole server | Developer product | 35 |
| Wake the Giant, 5 minute server cooldown | Developer product | 75 |
| Blob hats and skins | Game passes | 75-250 |

- I will create these items and give you the IDs. Until then use ID 0 and hide any item whose ID is 0.
- Announce who used Lullaby or Wake the Giant. Disable the Wake button during its cooldown and during a Lullaby. If a purchase still arrives then, queue it so nobody pays for nothing.
- `ProcessReceipt` must never grant twice and never lose a purchase.
- No random paid boxes. No purchase popups in the first 5 minutes.

### First 5 minutes
1. **0:00** The tiny blob is crying. An arrow points to a french fry.
2. **0:45** The player feeds it and it reaches size 2 on the first bite.
3. **About 2:00** They can afford the second carry slot. Point to it once.
4. **About 3:00-5:00** The countertop unlocks with a short camera pan.

Use pictures and arrows. No text longer than 6 words.

---

## 4. Blender art

**Style:** chunky, rounded, toy-like cartoon. Bright flat colors, thick shapes, soft bevels, no tiny details. Everything must read clearly on a phone. Warm cozy kitchen, slightly spooky giant.

### Technical rules
- Write one Python script per asset and save it, so any model can be rebuilt or adjusted.
- 1 Blender unit = 1 stud. Set the importer's scale unit to match, as proven by the scale test.
- Hard limit of 20,000 triangles per mesh. Stay within the much lower budgets below.
- Apply all transforms. Put the origin at the bottom center. Face normals outward. No loose geometry, hidden faces or n-gons.
- All props share **one** small color palette texture. The blob body gets no texture, so code can recolor it.
- FBX export: Apply Scalings set to **FBX Unit Scale**, **Add Leaf Bones off**, Path Mode **Copy** with **Embed Textures** on.
- Names in PascalCase that match the config exactly, such as `Food_PizzaSlice`.
- Each script must check its own triangle count, size and applied transforms, and stop with an error if any is wrong.
- Render a preview of every asset next to a 5-stud-tall gray block for scale. Show me each batch for approval before export.

### Asset list

| Batch | Assets | Triangles each |
|---|---|---|
| A. Blob | Body, eyes, eyelids, mouth, plus add-ons: flames, ice spikes, slime drips, gold crown | Body 2,500, others 500 |
| B. Food | All 16 foods | 300-1,200 |
| C. Giant | Seated body, head, separate eyelids and eyes, chair, open slamming hand | 15,000 max per mesh |
| D. Kitchen | Floor, walls, window, cabinets, drawers, countertop, sink, stove, fridge with door, table | 500-4,000 |
| E. Props | Cups, bowls, pots, pans, spatula, books, dish towel, crates | 200-1,000 |
| F. Outside | Blob pen (3 upgrade looks), feeding bowl, trophy stand, 5 trophies, signs, fence, path | 300-2,000 |
| G. Blob shop | Party hat, crown, chef hat, sunglasses, sized for the blob only | 300-800 |

- Animate the blob and giant with code by moving and scaling separate pieces: breathing, blinking, squash and stretch, hand slam.
- Use simple invisible collision parts for floors, ramps and counters. Turn collision off on small decoration.

---

## 5. Code

- **ReplicatedStorage:** `GameConfig`, `FoodConfig`, `BlobConfig`, `Remotes`, `Assets`
- **ServerScriptService:** `DataService`, `FoodService`, `CarryService`, `NoiseService`, `GiantService`, `BlobService`, `UpgradeService`, `ShopService`, `TutorialService`
- **StarterPlayerScripts:** `InputController`, `CarryVisuals`, `HudController`, `GiantEffects`, `BlobEffects`, `ShopController`

Requirements:
- Keep a copy of every script as a file on disk as well as in Studio.
- Look up models by name in `Assets`. If one is missing, create a tagged gray placeholder and log a warning.
- The server stores each player's movement mode (sneak, walk, sprint), sets their speed, and works out noise from that mode plus whether they are really moving. Never accept a noise value from a client.
- **Saving:** use ProfileStore. If you cannot get it, write a DataStore wrapper with session locking, retries, autosave and `BindToClose`. If a player's data fails to load, never save over it.
- **Phones first:** large Sneak, Sprint and Grab buttons that avoid the jump button and thumbstick. Also support keyboard and gamepad.
- **Performance:** StreamingEnabled on, target 30+ FPS on a low-end phone, blob and food motion animated on the client.
- **Analytics:** log onboarding funnel steps, size-ups, breakouts, giant wake-ups, coins earned and spent, and shop opens with `AnalyticsService`.

---

## 6. Build order

Do one phase at a time. At the end of each, playtest it, report back, and **wait for my approval**.

1. **Is it fun?** Gray placeholders only. Floor and countertop, grab, carry, feed, grow, coins, second carry slot.
2. **The giant.** Noise meter, sneak and sprint, three giant states, hand slam, hiding spots.
3. **Art batches A and B.** Real blob and food, with all feeding effects.
4. **Art batches C, D and E.** Real giant, kitchen and props. Add the fridge and table areas.
5. **Progression.** Saving, all upgrades, forms, breakout, trophies, collection book, offline earnings, art batch F.
6. **Launch.** Tutorial, shop, art batch G, sounds, phone layout, analytics, final checks.

**Do not add** trading, extra giants, stealing from other players, or anything else not listed here. Put ideas in a "Later" list.

---

## 7. Final checks

- [ ] R6 and R15 avatars, and very small and very large ones, look exactly as they did on joining and can reach every area.
- [ ] Nothing is ever welded to or parented under a player's character.
- [ ] Zero objects tagged `Placeholder` and zero visible stock Parts or marketplace models.
- [ ] Every mesh is within its triangle budget.
- [ ] A new player feeds the blob within 60 seconds without help.
- [ ] The first breakout takes an average player about 45-70 minutes.
- [ ] Leaving and rejoining keeps coins, blob, upgrades, trophies and purchases.
- [ ] Fake client requests (far-away food, locked areas, too many items, spam) are rejected.
- [ ] Six players at once works with no errors in the output log.
- [ ] Every shop item grants correctly, once.

Start with **Phase 0** now. Do not begin Phase 1 until I approve.
