"""Fills page/ with everything the install page shows: packages, scripts and model data."""
import json
import os
import re
import shutil

import project

PAGE = os.path.join(project.ROOT, "page")
FILES = os.path.join(PAGE, "files")


def main():
    shutil.rmtree(FILES, ignore_errors=True)
    os.makedirs(FILES)
    install = os.path.join(project.ROOT, "install")
    for name in sorted(os.listdir(install)):
        shutil.copyfile(os.path.join(install, name), os.path.join(FILES, name + ".txt"))
    generator = os.path.join(project.ROOT, "blender", "HH_M01_AssetGenerator.py")
    shutil.copyfile(generator, os.path.join(FILES, "HH_M01_AssetGenerator.py.txt"))
    rows = [json.dumps({"number": number, "package": package, "class": cls, "path": path, "source": project.read(cls, path)})
            for number, package, cls, path in project.SCRIPTS]
    with open(os.path.join(PAGE, "scripts.json"), "w", encoding="utf-8") as handle:
        handle.write("[\n" + ",\n".join(rows) + "\n]\n")
    print("page: %d files, %d scripts" % (len(os.listdir(FILES)), len(rows)))


main()
