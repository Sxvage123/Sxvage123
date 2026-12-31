"""Describes the Studio hierarchy once, for the type checker, tests and installers."""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
RS = "ReplicatedStorage/HuntersHorizon"
SH = RS + "/Shared"
SS = "ServerScriptService/HuntersHorizon"
SP = "StarterPlayer/StarterPlayerScripts/HuntersHorizon"

# (number, package, class, path) in delivery order.
SCRIPTS = []


def _add(package, folder, names, cls="ModuleScript"):
    for name in names:
        SCRIPTS.append((len(SCRIPTS) + 1, package, cls, f"{folder}/{name}"))


_add("A", SH + "/Types", ["SharedTypes", "MovementTypes", "CameraTypes"])
_add("A", SH + "/Constants", ["ActionNames", "AttributeNames", "TagNames", "StateNames"])
_add("A", SH + "/Config", ["MovementConfig", "CameraConfig", "HUDConfig", "ResourceConfig", "TestingConfig"])
_add("A", SH + "/Utilities", ["Cleanup", "MathUtils", "RaycastUtils", "CooldownUtils", "CharacterUtils", "TargetUtils"])
_add("C", SS + "/Security", ["RateLimiter", "MovementValidator"])
_add("C", SS + "/Services", ["CharacterService", "ResourceService", "MovementService"])
_add("C", SS, ["ServerBootstrap"], "Script")
_add("C", SS + "/Testing", ["MovementTestSetup"], "Script")
_add("D", SP + "/Controllers", ["InputController", "CharacterController", "ResourceController"])
_add("D", SP + "/Movement", ["Sprint", "DoubleJump", "AirDash", "WallRun", "TreeHop"])
_add("D", SP + "/Controllers", ["MovementController"])
_add("E", SP + "/Controllers", ["LockOnController", "CameraController", "AnimationController", "EffectsController"])
_add("F", SP + "/Interface", ["ResourceBar", "LockOnReticle", "TreeHopIndicator", "MobileControls", "HUDBuilder"])
_add("F", SP + "/Controllers", ["HUDController"])
_add("F", SP, ["ClientBootstrap"], "LocalScript")

FOLDERS = [
    RS, SH, SH + "/Config", SH + "/Types", SH + "/Constants", SH + "/Utilities",
    RS + "/Remotes", RS + "/Remotes/Movement",
    RS + "/Assets", RS + "/Assets/Animations", RS + "/Assets/Animations/Movement",
    RS + "/Assets/Sounds", RS + "/Assets/Sounds/Movement",
    RS + "/Assets/VFX", RS + "/Assets/VFX/Movement",
    SS, SS + "/Services", SS + "/Security", SS + "/Testing",
    "ServerStorage/HuntersHorizon", "ServerStorage/HuntersHorizon/BlenderAssets",
    "ServerStorage/HuntersHorizon/BlenderAssets/Testing",
    SP, SP + "/Controllers", SP + "/Movement", SP + "/Interface",
    "Workspace/World", "Workspace/World/ArcZones", "Workspace/World/ArcZones/WhaleIsland",
    "Workspace/World/ArcZones/WhaleIsland/Traversal",
    "Workspace/World/ArcZones/WhaleIsland/Traversal/TreeHopNodes",
    "Workspace/World/ArcZones/WhaleIsland/Traversal/WallRunSurfaces",
    "Workspace/World/ArcZones/WhaleIsland/Traversal/MovementCourse",
    "Workspace/World/ArcZones/WhaleIsland/Traversal/Checkpoints",
    "Workspace/Characters", "Workspace/Characters/Enemies", "Workspace/Characters/Bosses",
    "Workspace/Characters/TrainingDummies", "Workspace/Characters/FriendlyNPCs",
    "Workspace/Runtime", "Workspace/Runtime/VisualEffects",
    "Workspace/Testing", "Workspace/Testing/MovementCourse", "Workspace/Testing/CameraTargets",
    "Workspace/Testing/CombatArena", "Workspace/Testing/TestSpawnPoints",
]
OTHERS = [
    ("RemoteEvent", RS + "/Remotes/Movement/MovementRequest"),
    ("RemoteEvent", RS + "/Remotes/Movement/MovementResponse"),
    ("ScreenGui", "StarterGui/HuntersHUD"),
]
SUFFIX = {"ModuleScript": ".luau", "Script": ".server.luau", "LocalScript": ".client.luau"}


def file_for(cls, path):
    return os.path.join(SRC, path + SUFFIX[cls])


def read(cls, path):
    with open(file_for(cls, path), encoding="utf-8") as handle:
        return handle.read()


def write_sourcemap(target):
    root = {"name": "HuntersHorizon", "className": "DataModel", "children": []}
    service_class = {"StarterPlayerScripts": "StarterPlayerScripts"}

    def node(path, cls="Folder"):
        current = root
        parts = path.split("/")
        for index, part in enumerate(parts):
            child = next((c for c in current["children"] if c["name"] == part), None)
            if child is None:
                if index == len(parts) - 1 and cls != "Folder":
                    kind = cls
                elif index == 0:
                    kind = part
                else:
                    kind = service_class.get(part, "Folder")
                child = {"name": part, "className": kind, "children": []}
                current["children"].append(child)
            current = child
        return current

    for folder in FOLDERS:
        node(folder)
    for cls, path in OTHERS:
        node(path, cls)
    for _, _, cls, path in SCRIPTS:
        entry = node(path, cls)
        if os.path.exists(file_for(cls, path)):
            entry["filePaths"] = [file_for(cls, path)]
    with open(target, "w", encoding="utf-8") as handle:
        json.dump(root, handle)


if __name__ == "__main__":
    import sys
    write_sourcemap(sys.argv[1])
