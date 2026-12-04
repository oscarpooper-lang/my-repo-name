#!/usr/bin/env python3
"""Roblox-aware typecheck: python3 tests/run_typecheck.py /path/to/luau-lsp /path/to/roblox-definitions.d.luau"""
import json
import pathlib
import subprocess
import sys
import tempfile

if len(sys.argv) != 3:
    raise SystemExit(__doc__)
root = pathlib.Path(__file__).resolve().parents[1]


def node(name, class_name, path=None, children=None):
    result = {"name": name, "className": class_name}
    if path is not None:
        result["filePaths"] = [str(path)]
    if children is not None:
        result["children"] = children
    return result


modules = [node(p.stem, "ModuleScript", p) for p in sorted(root.glob("*.luau")) if p.name != "ClientBootstrap.client.luau"]
for folder in ("Core", "Mesh3D", "Components", "Controllers", "Views"):
    folder_path = root / folder
    if folder_path.exists():
        modules.append(node(folder, "Folder", children=[node(p.stem, "ModuleScript", p) for p in sorted(folder_path.glob("*.luau"))]))

model = node("game", "DataModel", children=[
    node("ReplicatedStorage", "ReplicatedStorage", children=[node("RUN_FROM_MONSTERS_UI", "Folder", children=modules)]),
    node("StarterPlayer", "StarterPlayer", children=[node("StarterPlayerScripts", "StarterPlayerScripts", children=[
        node("ClientBootstrap", "LocalScript", root / "ClientBootstrap.client.luau")
    ])]),
])
with tempfile.TemporaryDirectory() as td:
    sourcemap = pathlib.Path(td) / "sourcemap.json"
    sourcemap.write_text(json.dumps(model), encoding="utf-8")
    subprocess.run(
        [sys.argv[1], "analyze", "--platform=roblox", f"--sourcemap={sourcemap}",
         f"--definitions={sys.argv[2]}", "--ignore=tests/**", str(root)],
        cwd=root,
        check=True,
    )
print("PASS: Roblox-aware Luau static analysis across Core, Mesh3D, Components, Controllers, and Views")
