#!/usr/bin/env python3
"""Run tests/heist_harness.lua without a Lua install, via the lupa package.

Usage from repo root:
    pip install lupa
    python3 tests/run_heist_harness.py
"""
import os
import pathlib
import sys
import tomllib

try:
    from lupa import LuaRuntime
except ImportError:
    sys.exit("lupa not installed: pip install lupa (or run the .lua file with Lua 5.4)")

root = pathlib.Path(__file__).resolve().parent.parent
os.chdir(root)

# Every file a resource names is there, and both pages share one look.
for manifest in sorted(root.glob("resources/*/resource.toml")):
    data = tomllib.loads(manifest.read_text())
    for name in data.get("server_scripts", []) + data.get("client_scripts", []) + data.get("files", []):
        if not (manifest.parent / name).is_file():
            sys.exit(f"FAIL: {manifest.parent.name} names {name}, which is missing")
tomllib.loads((root / "server.toml").read_text())
for shared in ("theme.css", "pad.js"):
    if len({(root / "resources" / r / "ui" / shared).read_bytes() for r in ("heist", "qwerty-core")}) != 1:
        sys.exit(f"FAIL: heist/ui/{shared} and qwerty-core/ui/{shared} differ")
print("ok - resource files and server.toml")

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute((root / "tests" / "heist_harness.lua").read_text())
