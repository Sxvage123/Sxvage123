#!/usr/bin/env python3
"""Pack src/ into RotRush.rbxlx, a Roblox XML place that opens directly in Studio.

    python3 tools/build_place.py            build the place
    python3 tools/build_place.py --check    reparse the place and compare it with src/

Standard library only. The same sources always give the same bytes.
"""
import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from xml.sax.saxutils import escape

ROOT = Path(__file__).resolve().parent.parent
CONTAINERS = {  # source folder -> path of the Folder it becomes
    "shared": ("ReplicatedStorage", "Shared"),
    "server": ("ServerScriptService", "Server"),
    "client": ("StarterPlayer", "StarterPlayerScripts", "Client"),
}
# Characters XML 1.0 cannot represent at all.
BAD_XML = re.compile("[\x00-\x08\x0b\x0c\x0e-\x1f\ufffe\uffff]")


class Node:
    def __init__(self, cls, name, props=(), children=(), source=None):
        self.cls, self.name = cls, name
        self.props, self.children, self.source = list(props), list(children), source


def read_source(path):
    text = path.read_bytes().decode("utf-8-sig").replace("\r\n", "\n").replace("\r", "\n")
    if BAD_XML.search(text):
        raise SystemExit(f"{path}: contains a control character that XML cannot store")
    return text


def script_kind(filename):
    """(ClassName, instance name) for a source file, or None if it is not one."""
    for suffix, cls in ((".server.luau", "Script"), (".client.luau", "LocalScript"), (".luau", "ModuleScript")):
        if filename.endswith(suffix):
            return cls, filename[: -len(suffix)]
    return None


def scan(folder):
    nodes, seen = [], {}
    for path in sorted(folder.iterdir(), key=lambda p: p.name) if folder.is_dir() else []:
        if path.name.startswith("."):
            continue
        if path.is_dir():
            node = Node("Folder", path.name, children=scan(path))
        else:
            kind = script_kind(path.name)
            if kind is None:
                print(f"warning: ignoring {path}", file=sys.stderr)
                continue
            if kind[1] == "init":
                raise SystemExit(f"{path}: init files are not supported by this builder")
            node = Node(kind[0], kind[1], source=read_source(path))
        if node.name in seen:
            raise SystemExit(f"{path}: would share the name {node.name!r} with {seen[node.name]}")
        seen[node.name] = path
        nodes.append(node)
    return nodes


def max_players():
    match = re.search(r"^Config\.MaxPlayers\s*=\s*(\d+)", read_source(ROOT / "src/shared/Config.luau"), re.M)
    return match.group(1) if match else "8"


def build_tree():
    src = ROOT / "src"
    players = max_players()
    return [
        Node("Workspace", "Workspace", [("bool", "StreamingEnabled", "false")]),
        Node("Players", "Players", [
            ("bool", "CharacterAutoLoads", "true"),
            ("int", "MaxPlayersInternal", players),
            ("int", "PreferredPlayersInternal", players),
        ]),
        Node("Lighting", "Lighting", [("token", "Technology", "4")]),  # 4 = Future; scripts cannot set it
        Node("ReplicatedStorage", "ReplicatedStorage", children=[
            Node("Folder", "BrainrotModels"),
            Node("Folder", "Shared", children=scan(src / "shared")),
        ]),
        Node("ServerScriptService", "ServerScriptService",
             children=[Node("Folder", "Server", children=scan(src / "server"))]),
        Node("ServerStorage", "ServerStorage"),
        Node("StarterGui", "StarterGui"),
        Node("StarterPack", "StarterPack"),
        Node("StarterPlayer", "StarterPlayer", children=[
            Node("StarterPlayerScripts", "StarterPlayerScripts",
                 children=[Node("Folder", "Client", children=scan(src / "client"))]),
            Node("StarterCharacterScripts", "StarterCharacterScripts"),
        ]),
        Node("SoundService", "SoundService"),
    ]


def source_xml(text):
    # A CDATA section cannot contain its own terminator, and `t[a[1]]>0` is legal Luau.
    # Those few files use ordinary escaped text, which every XML reader decodes the same way.
    if "]]>" in text:
        return escape(text)
    return f"<![CDATA[{text}]]>"


def render(tree):
    out = [
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">',
        "\t<External>null</External>",
        "\t<External>nil</External>",
    ]
    count = 0

    def emit(node, depth):
        nonlocal count
        tab = "\t" * depth
        out.append(f'{tab}<Item class="{node.cls}" referent="RBX{count:08X}">')
        count += 1
        out.append(f"{tab}\t<Properties>")
        out.append(f'{tab}\t\t<string name="Name">{escape(node.name)}</string>')
        for kind, name, value in node.props:
            out.append(f'{tab}\t\t<{kind} name="{name}">{escape(value)}</{kind}>')
        if node.source is not None:
            out.append(f'{tab}\t\t<ProtectedString name="Source">{source_xml(node.source)}</ProtectedString>')
        out.append(f"{tab}\t</Properties>")
        for child in node.children:
            emit(child, depth + 1)
        out.append(f"{tab}</Item>")

    for node in tree:
        emit(node, 1)
    out.append("</roblox>\n")
    return "\n".join(out)


def expected_scripts():
    """Every source on disk, found independently of the packer: {instance path: (class, source)}."""
    result = {}
    for path in sorted((ROOT / "src").rglob("*.luau")):
        rel = path.relative_to(ROOT / "src")
        kind = script_kind(path.name)
        if rel.parts[0] not in CONTAINERS or len(rel.parts) < 2:
            raise SystemExit(f"{path}: not under src/shared, src/server or src/client")
        result[CONTAINERS[rel.parts[0]] + rel.parts[1:-1] + (kind[1],)] = (kind[0], read_source(path))
    return result


def check(output):
    if not output.is_file():
        return [f"{output} does not exist; build it first"]
    problems, packed, referents, items = [], {}, set(), {}
    root = ET.parse(output).getroot()

    def walk(element, path):
        for item in element.findall("Item"):
            name = item.find("Properties/string[@name='Name']").text
            here, cls, ref = path + (name,), item.get("class"), item.get("referent")
            if ref in referents:
                problems.append(f"duplicate referent {ref}")
            referents.add(ref)
            if here in items:
                problems.append(f"two instances at {'.'.join(here)}")
            items[here] = cls
            source = item.find("Properties/ProtectedString[@name='Source']")
            if source is not None:
                packed[here] = (cls, source.text or "")
            walk(item, here)

    walk(root, ())
    expected = expected_scripts()
    for path in sorted(expected.keys() | packed.keys()):
        label = ".".join(path)
        if path not in packed:
            problems.append(f"missing from the place: {label}")
        elif path not in expected:
            problems.append(f"in the place but not in src/: {label}")
        elif packed[path][0] != expected[path][0]:
            problems.append(f"{label}: class {packed[path][0]}, expected {expected[path][0]}")
        elif packed[path][1] != expected[path][1]:
            problems.append(f"source differs from disk: {label}")
    for folder in [*CONTAINERS.values(), ("ReplicatedStorage", "BrainrotModels")]:
        if items.get(folder) != "Folder":
            problems.append(f"missing Folder {'.'.join(folder)}")
    if output.read_bytes() != render(build_tree()).encode("utf-8"):
        problems.append("the place is not what a fresh build would produce; rebuild it")
    if not problems:
        print(f"OK: {output.name} holds {len(packed)} scripts, all identical to src/ ({len(items)} instances)")
    return problems


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="verify an existing place instead of building")
    parser.add_argument("-o", "--output", type=Path, default=ROOT / "RotRush.rbxlx")
    args = parser.parse_args()
    if args.check:
        problems = check(args.output)
        for problem in problems:
            print(f"FAIL: {problem}")
        return 1 if problems else 0
    data = render(build_tree()).encode("utf-8")
    ET.fromstring(data)
    args.output.write_bytes(data)
    print(f"wrote {args.output} ({len(data):,} bytes, {len(expected_scripts())} scripts)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
