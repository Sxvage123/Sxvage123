# Getting the models into your game

You do this once, on a computer with Roblox Studio. It takes about 10 minutes, mostly waiting.

**You can skip it to try the game.** The Blender models are packed inside the place file, so pressing Play should already show them. Do it before you publish for real players: permanent models load faster and use less phone memory.

## 1. Keep everyone's avatar exactly as they made it
1. In Studio, open the **Avatar** tab and click **Avatar Settings**.
2. Set the preset to **Player Choice**. That loads avatars with no changes.
3. Click the **⋯** button and choose **R15 and R6**.

Scripts are not allowed to change this, so it has to be you.

## 2. Publish the game (it can stay private)
1. Open `FeedYourBlob.rbxlx` in Studio while signed in.
2. Click **File > Publish**, fill in the name, and click **Save**.

## 3. Install the models with one line
1. Make sure the game is **not** playing.
2. Press **Ctrl+9** (Mac: **⌘+9**) to open the Command Bar.
3. Open the **Output** window too, so you can watch.
4. Paste this and press Enter:

   ```lua
   require(game.ReplicatedStorage.Shared.Models.Installer).run()
   ```
5. Wait for **Done**. It may pause for a minute when Roblox asks it to slow down. That is normal.
6. Check that it says **0 failed**. If not, run the same line again. It only redoes what is missing.
7. Press **Ctrl+S**, then **File > Publish** again.

This uploads the models to the account you are signed in to. If the game belongs to a group, use step 3B instead.

## 3B. Backup way: import the files by hand
Only needed if step 3 does not work.

1. In **ReplicatedStorage**, make a **Folder** named exactly `Assets`.
2. Click **File > Import** and pick an `.fbx` file from `art/out`.
3. Leave the settings alone, but check that **Ignore Vertex Colors** is **off**. The colors are painted on the models.
4. Click **Import**, then drag the new model from **Workspace** into `Assets`.
5. Repeat for every `.fbx` file.

Do not rename anything. Size and position do not matter, because the game fixes both.

## 4. Check it worked
Press Play and look at the Output window.

| What you see | What it means |
|---|---|
| Colorful models, no `[Models]` messages | It worked |
| Gray blocks | That model is missing. Do step 3 again |
| "has the wrong shape" | An old model is in `Assets`. Delete it and do step 3 again |
| "Could not build" | The built-in backup is blocked. Do step 3, or turn on **Allow Mesh / Image APIs** in **Experience Settings > Security** |

If the models look fine but are not painted, "Ignore Vertex Colors" was on during import. Delete them and import again.
