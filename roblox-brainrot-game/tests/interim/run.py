#!/usr/bin/env python3
"""Interim harness runner: Luau translated to Lua 5.4 and run in the system's liblua5.4.

    python3 tests/interim/run.py [--filter TEXT] [--seed N] [--fuzz SECONDS] [--check-only]

Handy where no Luau VM is available. tests/runner (the real Luau VM) is the authoritative one.
"""
import argparse
import ctypes
import ctypes.util
import sys
from pathlib import Path

sys.dont_write_bytecode = True
from luau_to_lua import translate  # noqa: E402

TESTS = Path(__file__).resolve().parent.parent
SRC = TESTS.parent / "src"


class Lua:
    def __init__(self):
        lib = self.lib = ctypes.CDLL(ctypes.util.find_library("lua5.4") or "liblua5.4.so.0")
        ptr, text, num = ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int
        lib.luaL_newstate.restype = ptr
        lib.luaL_openlibs.argtypes = [ptr]
        lib.luaL_loadbufferx.argtypes = [ptr, text, ctypes.c_size_t, text, text]
        lib.lua_pcallk.argtypes = [ptr, num, num, num, ctypes.c_ssize_t, ptr]
        lib.lua_tolstring.argtypes = [ptr, num, ptr]
        lib.lua_tolstring.restype = text
        lib.lua_pushlstring.argtypes = [ptr, text, ctypes.c_size_t]
        lib.lua_setglobal.argtypes = [ptr, text]
        lib.lua_settop.argtypes = [ptr, num]
        self.state = lib.luaL_newstate()
        lib.luaL_openlibs(self.state)

    def run(self, code, name):
        data = code.encode()
        if self.lib.luaL_loadbufferx(self.state, data, len(data), b"=" + name.encode(), b"t") \
                or self.lib.lua_pcallk(self.state, 0, 1, 0, 0, None):
            raise SystemExit("lua: " + (self.lib.lua_tolstring(self.state, -1, None) or b"?").decode(errors="replace"))
        value = self.lib.lua_tolstring(self.state, -1, None)
        self.lib.lua_settop(self.state, -2)
        return value

    def set(self, name, text):
        data = text.encode()
        self.lib.lua_pushlstring(self.state, data, len(data))
        self.lib.lua_setglobal(self.state, name.encode())


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--filter", default="")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--fuzz", type=int, default=300, help="virtual seconds per fuzz scenario")
    ap.add_argument("--src", type=Path, default=SRC, help="test another copy of src/")
    ap.add_argument("--check-only", action="store_true")
    args = ap.parse_args()

    lua = Lua()
    lua.run("CODE, HOST = {}, { files = {}, harness = {} }", "setup")
    bad = 0
    sources = sorted(args.src.rglob("*.luau"))
    for path in sources + sorted((TESTS / "harness").glob("*.luau")):
        source = path.read_text("utf-8")
        try:
            code = translate(source, str(path))
        except SyntaxError as err:
            bad += 1
            print(f"SYNTAX {err}")
            continue
        key = path.relative_to(args.src).as_posix() if path in sources else path.stem
        for name, text in (("S", source), ("T", code), ("K", key)):
            lua.set(name, text)
        lua.run(f"assert(load(T, '=' .. K)); CODE[S] = T; HOST.{'files' if path in sources else 'harness'}[K] = S", "setup")
    print(f"syntax: {len(sources)} files in src/, {bad} bad")
    if bad or args.check_only:
        return 1 if bad else 0

    lua.run((Path(__file__).parent / "prelude.lua").read_text(), "prelude")
    lua.set("FILTER", args.filter)
    lua.run(f"HOST.filter, HOST.seed, HOST.fuzz = FILTER, {args.seed}, {args.fuzz}", "setup")
    failures = lua.run("""
        io.stdout:setvbuf("line")
        HOST.print = print
        HOST.compile = function(source, name, env)
            env.__iter, env.__cat, env.__if = __iter, __cat, __if
            return assert(load(assert(CODE[source], "source was not translated"), name, "t", env))
        end
        return HOST.compile(HOST.harness.main, "=main", setmetatable({}, { __index = _G }))()(HOST)
    """, "run")
    return 1 if float(failures) else 0


if __name__ == "__main__":
    sys.exit(main())
