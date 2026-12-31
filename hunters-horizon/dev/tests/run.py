"""Runs the offline tests: python3 dev/tests/run.py [test file] [--filter text]

Needs the `luau` command line tool and the Roblox API definitions of luau-lsp
(environment variables LUAU and DEFS).
"""
import os
import re
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import project  # noqa: E402


def luau_string(text):
    level = 1
    while "]" + "=" * level + "]" in text:
        level += 1
    fence = "=" * level
    return "[%s[\n%s]%s]" % (fence, text, fence)


def parse_definitions(path):
    text = open(path, encoding="utf-8").read()
    classes, enums = {}, {}
    pattern = re.compile(
        r"^declare (?:extern type|class) (\w+)(?: extends (\w+))?(?: with)?(?: end$|$(.*?)^end$)", re.S | re.M)
    for match in pattern.finditer(text):
        name, parent = match.group(1), match.group(2)
        body = match.group(3) or ""
        if name.startswith("Enum"):
            if name.endswith("_INTERNAL"):
                enums[name[4:-9]] = re.findall(r"^\t(\w+): Enum", body, re.M)
            continue
        members = {}
        for line in body.split("\n"):
            found = re.match(r"^\t(?:read )?(\w+): (.+)$", line)
            if found:
                members[found.group(1)] = found.group(2).strip()
        classes[name] = (parent, members)
    return classes, enums


def build_bundle(test_file):
    classes, enums = parse_definitions(os.environ["DEFS"])
    out = ["local SOURCES = {"]
    for number, package, cls, path in project.SCRIPTS:
        out.append('\t{ Number = %d, Package = "%s", Class = "%s", Path = "%s", Source = %s },'
                   % (number, package, cls, path, luau_string(project.read(cls, path))))
    out.append("}")
    out.append("local FOLDERS = {%s}" % ", ".join('"%s"' % f for f in project.FOLDERS))
    out.append("local OTHERS = {%s}" % ", ".join('{"%s", "%s"}' % o for o in project.OTHERS))
    # Loaded as text: one Luau function may not hold this many constants.
    rows = []
    for name, (parent, members) in classes.items():
        fields = ";".join("%s=%s" % (k, v.replace(";", ",")) for k, v in members.items())
        rows.append("%s|%s|%s" % (name, parent or "", fields))
    out.append("local CLASS_TEXT = " + luau_string("\n".join(rows)))
    out.append("local ENUM_TEXT = " + luau_string("\n".join("%s|%s" % (k, ",".join(v)) for k, v in enums.items())))
    out.append("""
local CLASSES, ENUMS = {}, {}
for line in string.gmatch(CLASS_TEXT, "[^\\n]+") do
	local name, parent, fields = string.match(line, "^(%w+)|(%w*)|(.*)$")
	if name then
		local members = {}
		for field in string.gmatch(fields, "[^;]+") do
			local key, kind = string.match(field, "^([%w_]+)=(.*)$")
			members[key] = kind
		end
		CLASSES[name] = { Super = if parent ~= "" then parent else nil, Members = members }
	end
end
for line in string.gmatch(ENUM_TEXT, "[^\\n]+") do
	local name, items = string.match(line, "^([%w_]+)|(.*)$")
	ENUMS[name] = string.split(items, ",")
end
""")
    for label, name in (("DATATYPES", "datatypes.luau"), ("ENGINE", "engine.luau"), ("HARNESS", "harness.luau")):
        out.append("local %s = %s" % (label, luau_string(open(os.path.join(HERE, name), encoding="utf-8").read())))
    installers = os.path.join(os.path.dirname(os.path.dirname(HERE)), "install")
    out.append("local INSTALLERS = {}")
    if os.path.isdir(installers):
        for name in sorted(os.listdir(installers)):
            if name.endswith(".luau") or name.endswith(".lua") or name.endswith(".txt"):
                out.append('INSTALLERS["%s"] = %s' % (
                    name, luau_string(open(os.path.join(installers, name), encoding="utf-8").read())))
    # Mesh names and sizes measured in the FBX files that Blender exported.
    models = open(os.path.join(HERE, "blender_models.txt"), encoding="utf-8").read()
    out.append("local MODELS = " + models)
    out.append("local TEST = " + luau_string(open(test_file, encoding="utf-8").read()))
    out.append("""
local ARGS = { ... }
local Types = loadstring(DATATYPES, "datatypes")()
local function newEngine()
	return loadstring(ENGINE, "engine")(loadstring(DATATYPES, "datatypes")(), CLASSES, ENUMS)
end
local harness = loadstring(HARNESS, "harness")({
	NewEngine = newEngine, Sources = SOURCES, Folders = FOLDERS, Others = OTHERS, Installers = INSTALLERS, Models = MODELS, Filter = ARGS[1],
})
loadstring(TEST, "test")(harness)
harness.Finish()
""")
    return "\n".join(out)


def main():
    arguments = sys.argv[1:]
    text_filter = ""
    if "--filter" in arguments:
        index = arguments.index("--filter")
        text_filter = arguments[index + 1]
        del arguments[index:index + 2]
    files = arguments or [os.path.join(HERE, n) for n in sorted(os.listdir(HERE)) if n.startswith("test_")]
    processes = []
    folder = tempfile.mkdtemp()
    for test_file in files:
        target = os.path.join(folder, os.path.basename(test_file))
        with open(target, "w", encoding="utf-8") as handle:
            handle.write(build_bundle(test_file))
        processes.append((test_file, subprocess.Popen(
            [os.environ["LUAU"], "-O1", target, "-a", text_filter],
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)))
    failed = False
    for test_file, process in processes:
        output, _ = process.communicate(timeout=300)
        print("== " + os.path.basename(test_file))
        print(output.rstrip())
        failed = failed or process.returncode != 0 or "FAILED" in output or "ALL PASSED" not in output
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
