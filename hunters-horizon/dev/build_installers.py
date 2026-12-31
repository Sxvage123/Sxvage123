"""Builds the Command Bar installers in install/ from src/ and dev/installers/."""
import os

import project

HERE = os.path.dirname(os.path.abspath(__file__))
TARGET = os.path.join(project.ROOT, "install")
MODELS = ["Platform", "Wall", "Tree", "Branch", "Target", "Arch", "Rock"]
NEXT = {
    "A": "package B (Blender models) or package C.",
    "C": "package D.",
    "D": "package E.",
    "E": "package F.",
    "F": "package G, the final activation command.",
}
FILES = {
    "A": "A_Install_Foundation.luau",
    "C": "C_Install_Server.luau",
    "D": "D_Install_Movement.luau",
    "E": "E_Install_LockOn_Camera.luau",
    "F": "F_Install_HUD.luau",
}


def template(name):
    with open(os.path.join(HERE, "installers", name), encoding="utf-8") as handle:
        return handle.read()


def quote(text):
    level = 2
    while "]" + "=" * level + "]" in text:
        level += 1
    return "[%s[\n%s]%s]" % ("=" * level, text, "=" * level)


def checksum(text):
    total = 7
    for byte in text.encode("utf-8"):
        total = (total * 31 + byte) % 2147483647
    return total


def normalized(source):
    return source.replace("\r\n", "\n").rstrip()


def common(text):
    folders = "\n" + "".join('\t"%s",\n' % path for path in project.FOLDERS)
    others = "\n" + "".join('\t{ Class = "%s", Path = "%s" },\n' % entry for entry in project.OTHERS)
    models = " " + ", ".join('"HH_Test%s"' % name for name in MODELS) + " "
    return text.replace("@FOLDERS@", folders).replace("@OTHERS@", others).replace("@MODELS@", models)


def write(name, text):
    with open(os.path.join(TARGET, name), "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    print("%-34s %6.1f KB" % (name, len(text.encode("utf-8")) / 1000))


def main():
    os.makedirs(TARGET, exist_ok=True)
    for package, file_name in FILES.items():
        scripts = [entry for entry in project.SCRIPTS if entry[1] == package]
        rows = []
        for number, _, cls, path in scripts:
            source = project.read(cls, path).rstrip() + "\n"
            rows.append('{ Number = %d, Class = "%s", Path = "%s", Source = %s },' % (number, cls, path, quote(source)))
        text = common(template("install.luau"))
        text = text.replace("@PACKAGE@", package).replace("@COUNT@", str(len(scripts))).replace("@NEXT@", NEXT[package])
        text = text.replace("\t@EXTRA@\n", template("properties.luau") if package == "A" else "")
        write(file_name, text.replace("@SCRIPTS@", "\n".join(rows)))

    rows = []
    for number, package, cls, path in project.SCRIPTS:
        source = normalized(project.read(cls, path))
        tail = source[-60:]
        rows.append("\t{ Number = %d, Package = \"%s\", Class = \"%s\", Path = \"%s\", Checksum = %d, Tail = %s }," % (
            number, package, cls, path, checksum(source), '"%s"' % tail.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t")))
    write("G_Activate.luau", common(template("activate.luau")).replace("@SCRIPTS@", "\n".join(rows)))
    write("B_Normalize_Models.luau", common(template("normalize.luau")))
    write("B_Optional_TreeHopNodes.luau", template("treehop.luau"))


main()
