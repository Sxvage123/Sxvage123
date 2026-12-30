# 05: Getting models into Roblox
One `ModelLibrary` that finds a model by name in this order: imported asset, embedded Blender mesh data built at runtime, tagged gray placeholder.
- Export one FBX per batch so the user imports a handful of files, not dozens.
- Write `docs/IMPORT-GUIDE.md` in plain steps for someone who has never done it.
**Done when:** all three paths are tested, encoded mesh data decodes back to the same triangles, and a missing model never breaks the game.
