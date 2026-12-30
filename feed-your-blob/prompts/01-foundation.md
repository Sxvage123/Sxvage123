# 01: Foundation
Set up a project that builds into a Roblox place file and can be tested without Studio.
- `tools/setup.sh` reinstalls every tool on a fresh machine.
- Rojo project: `src/shared` to ReplicatedStorage, `src/server` to ServerScriptService, `src/client` to StarterPlayerScripts.
- A fake Roblox engine for Lune (`tests/engine`): instances, signals, services, remotes, DataStores, a clock that can be stepped, and fake players. It must reject class and property names that do not exist in Roblox's real API, so typos fail tests.
- One command, `tools/check.sh`, that formats, lints, tests and builds.
**Done when:** `check.sh` passes, a deliberately broken property name fails a test, and the built place contains the expected tree.
