# Progress

Working through `prompts/` one at a time until **2pm America/Chicago, Wednesday 2026-12-30** (20:00 UTC).
Roblox Studio is not available on the build machine, so "tested" means tested in the fake engine in `tests/engine`, or by rendering in Blender. Nothing here has been played in Studio yet.

| # | Prompt | Status | How it was tested |
|---|---|---|---|
| 01 | Foundation | Done | 8 tests, plus 11 deliberate breaks across 01 and 02, all caught |
| 02 | Game math | Done | 14 tests, 240 simulated players |
| 03 | Blob model | Next | |
| 04 | Food models | Queued | |
| 05 | Getting models into Roblox | Queued | |
| 06 | Saving | Queued | |
| 07 | Core loop | Queued | |
| 08 | Controls and HUD | Queued | |
| 09 | Noise and the giant | Queued | |
| 10 | Giant model | Queued | |
| 11 | Kitchen | Queued | |
| 12 | Props, hiding spots, pens | Queued | |
| 13 | Progression | Queued | |
| 14 | Shop | Queued | |
| 15 | First 5 minutes | Queued | |
| 16 | Game feel | Queued | |
| 17 | Bug hunt | Queued | |
| 18 | Polish loop | Queued | |

## Facts worth remembering
- Tools: `tools/setup.sh` installs, `tools/check.sh` must pass before anything is called done.
- Blender 5.3.1 runs headless. Only the Cycles engine can render here (no GPU).
- First breakout in simulation: high skill 42 min, average 56, low 84. Trip times are guesses until someone plays it.
- FBX is the import format: the importer puts named MeshParts straight inside one Model.
- `AssetService:CreateMeshPartAsync` can build a MeshPart from an `EditableMesh` at runtime. Published games need "Allow Mesh / Image APIs" switched on, so imported assets stay the main path.

## The user must do these in Studio
- Avatar Settings: preset **Player Choice**, and avatar type **R15 and R6**, so nobody's avatar is changed. Scripts cannot set this.

## Known problems
- None yet.
