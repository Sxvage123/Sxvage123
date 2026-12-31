"""Static review of all scripts: structure, names, dependencies and forbidden APIs.
Types, configuration keys and method signatures are checked by check.sh."""
import re
import sys

import project

problems = []
sources = {path: project.read(cls, path) for _, _, cls, path in project.SCRIPTS}
classes = {path: cls for _, _, cls, path in project.SCRIPTS}


def check(condition, message):
    if not condition:
        problems.append(message)


def code(text):
    text = re.sub(r"--\[(=*)\[.*?\]\1\]", "", text, flags=re.S)
    return re.sub(r"--[^\n]*", "", text)


check(len(sources) == 45, "45 scripts expected")
FORBIDDEN = [
    r"\bBodyVelocity\b", r"\bBodyPosition\b", r"\bBodyGyro\b", r"\bBodyForce\b", r"(?<![\w.:])wait\(", r"(?<![\w.:])spawn\(",
    r"(?<![\w.:])delay\(", r"Humanoid:LoadAnimation", r"\b_G\b", r"\bshared\b", r"\bloadstring\b", r"require\(\d", r"rbxassetid",
    r"rbxasset:", r"assetdelivery", r"\.Source\b", r":\s*any\b", r"SetPrimaryPartCFrame", r"\bTODO\b", r"\bFIXME\b",
    r"\bplaceholder\b", r"while true do", r"\bNen\b", r"FindPartOnRay", r"\bRenderStepped:wait", r":connect\(",
]
graph = {}
for path, text in sources.items():
    body = code(text)
    check(text.startswith("--!strict\n"), path + " does not start with strict mode")
    for pattern in FORBIDDEN:
        # CharacterUtils may name the prefix, because it accepts animation ids that you paste yourself.
        if pattern == "rbxassetid" and path.endswith("/CharacterUtils"):
            check(re.search(r"rbxassetid://\d", body) is None, path + " contains an asset id")
            continue
        check(re.search(pattern, body) is None, path + " uses " + pattern)
    if classes[path] == "ModuleScript":
        returns = re.findall(r"^return .*$", text, flags=re.M)
        check(len(returns) == 1 and text.rstrip().endswith(returns[0]), path + " needs one final return")
    names = {}
    for name, expression in re.findall(r"local (\w+) = require\((?!game)([^)]*)\)", body):
        module = expression.split(".")[-1].strip('"[] ')
        matches = [other for other in sources if other.split("/")[-1] == module]
        check(len(matches) == 1, path + " requires unknown " + expression)
        names[name] = matches
        graph.setdefault(path, []).extend(matches)
    for name in names:
        check(len(re.findall(r"\b%s\b" % name, body)) > 1, path + " never uses " + name)

state = {}


def visit(path, trail):
    if state.get(path) == "done":
        return
    if path in trail:
        problems.append("circular: " + " -> ".join(p.split("/")[-1] for p in trail[trail.index(path):] + [path]))
        return
    for other in graph.get(path, []):
        visit(other, trail + [path])
    state[path] = "done"


for path in sources:
    visit(path, [])
everything = "\n".join(code(text) for text in sources.values())
for name in ("MovementRequest", "MovementResponse"):
    check(everything.count(name) >= 2, "remote %s is not used on both sides" % name)
for constant in ("TagNames", "AttributeNames", "ActionNames", "StateNames"):
    path = next(p for p in sources if p.endswith("/" + constant))
    for key in re.findall(r"^\t(\w+) = ", sources[path], flags=re.M):
        uses = len(re.findall(r"%s\.%s\b|\"%s\"" % (constant, key, key), everything))
        check(uses > 0, "%s.%s is never used" % (constant, key))
generator = open(project.ROOT + "/blender/HH_M01_AssetGenerator.py", encoding="utf-8").read()
testing = next(text for p, text in sources.items() if p.endswith("/TestingConfig"))
styles = set(re.findall(r"^\t(HH_Test\w+_\w+) = style", testing, flags=re.M))
meshes = set(re.findall(r'"(HH_Test\w+_\w+)": "[0-9A-F]{6}"', generator))
check(styles == meshes and len(meshes) == 18, "mesh names differ: %s" % (styles ^ meshes))
colors = dict(re.findall(r'"(HH_Test\w+_\w+)": "([0-9A-F]{6})"', generator))
for name, value in re.findall(r'(HH_Test\w+_\w+) = style\("#([0-9A-F]{6})"', testing):
    check(colors.get(name) == value, "color differs: " + name)
print("static review: %d scripts, %d dependencies, %d problems" % (len(sources), sum(map(len, graph.values())), len(problems)))
print("\n".join(problems))
sys.exit(1 if problems else 0)
