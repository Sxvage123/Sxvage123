# Hunter's Horizon: Milestone 1

A movement, camera and interface prototype for Roblox: sprint, double jump, dash, wall-run, tree-hop, lock-on, stamina and HUD. All visible models come from Blender.

| Folder | Content |
| --- | --- |
| `src/` | The 45 Luau scripts, stored under their Explorer paths |
| `blender/` | `HH_M01_AssetGenerator.py` for Blender 4.5 LTS and the files it produced |
| `install/` | Packages to paste into the Studio Command Bar, in this order: A, B (after the FBX import), C, D, E, F, G |
| `page/` | The step-by-step install page with controls, 85 acceptance tests and troubleshooting |
| `dev/` | Type check, static review and the offline tests |

## Checks

- `dev/check.sh`: strict type check with both Luau solvers (needs `luau-lsp`)
- `dev/static_review.py`: structure, dependencies, names and forbidden APIs
- `dev/tests/run.py`: runs the unchanged scripts in an offline simulation of the Roblox engine (needs the `luau` command)
- `dev/build_installers.py`, then `dev/build_page.py`: rebuild `install/` and `page/` after a change in `src/`

The simulation is not Roblox Studio. The acceptance tests on the install page still have to be done there.
