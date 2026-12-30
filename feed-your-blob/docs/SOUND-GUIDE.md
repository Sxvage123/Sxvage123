# Turning the sounds on

The game has its own 23 sounds: 20 effects and 3 pieces of music. They are finished files in
`audio/out/`. Roblox only plays sounds that belong to your account, so you upload them once and paste
the numbers. That takes about ten minutes. Until then the game works fine: grabbing and gulping use two
little sounds that are part of Roblox, and the rest is quiet.

## 1. Upload the files

1. Open the game in Roblox Studio and publish it once (**File > Publish to Roblox**). The upload needs
   to know which game the sounds are for.
2. Open the **Asset Manager** (a button in the **View** or **Window** tab, depending on your version) and press the import button (the arrow).
3. Pick all `.ogg` files in `audio/out/` at once. `waveforms.png` in there is only a picture; leave it out.
4. Wait until Roblox has checked them. This often takes a minute, sometimes longer.

Roblox limits how many sounds one account can upload per month. The 23 files fit in the limit for
accounts without an ID check (100 per 30 days when this was written).

If the game belongs to a **group**, upload the sounds to the same group. Otherwise the game is not allowed
to play them.

## 2. Paste the numbers

1. In the Asset Manager, right-click a sound and choose **Copy asset ID** (or open it on the Creator
   Dashboard; the number is in the address).
2. Open `src/shared/Config/SoundConfig.luau`. Every sound has one line. Replace its `0`:

   ```lua
   Gulp = { SoundId = 1234567890, StandIn = SPLAT, Volume = 0.8, ... },
   ```

   Working only in Studio? It is the same list at **ReplicatedStorage > Shared > Config > SoundConfig**.
3. Press Play and listen. A wrong number shows up as a red line in the Output window. The game keeps
   running, without that one sound.

You can do them one at a time. Good ones to start with: `Gulp`, `Grab`, `SizeUp`, `Slam`, `Growl`, `Alert`
and the three pieces of music.

## 3. What each file is

| File | When you hear it |
| --- | --- |
| Tap, No, Buy, Coins | a button, "that does not work", something bought, money you earned while away |
| Grab, Drop, Gulp | food in your hands, food put down, every bite |
| SizeUp, Happy, Cry, BreakOut | a new size, the first bite ever, a hungry blob nearby, the fence flies apart |
| Snore, Growl, Sneeze | the giant asleep, waking up, woken by someone who paid for it |
| Whoosh, Slam, Alert | his hand comes down, hits the floor, comes down on *you* |
| Caught, Phew, Pot | he got you, he missed you, a pot fell over |
| MusicYard, MusicHouse, MusicDanger | outside, inside, and while he is awake |

## 4. Louder, softer, different

- `Volume` on each line goes from 0 to 1. `EffectsVolume` and `MusicVolume` further down change all at once.
- `Buzz.Enabled = false` turns off the little buzzes in phones and gamepads.
- To change a sound itself, edit its few lines in `audio/make.py`, run `python3 audio/make.py Gulp`, listen to
  `audio/out/Gulp.ogg` and upload it again.
- Using a sound from somewhere else? Only one you may use: your own, or from the Creator Store. Put its length
  in seconds in `src/shared/Config/SoundLengths.luau`.

Players can turn sound and buzzing down in Roblox's own menu, so the game has no extra buttons for it.
