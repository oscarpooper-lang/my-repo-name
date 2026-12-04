#!/usr/bin/env python3
"""Run a lightweight UI construction smoke test, including Core and Mesh3D modules."""
import pathlib
import subprocess
import sys
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
text = (root / "tests/ui_smoke_prefix.luau.txt").read_text(encoding="utf-8")
for folder in ("Core", "Mesh3D", "Components", "Controllers", "Views"):
    text += f'\nlocal folder_{folder} = Instance.new("Folder"); folder_{folder}.Name="{folder}"; folder_{folder}.Parent=root\n'
for path in sorted(root.rglob("*.luau")):
    if path.name == "ClientBootstrap.client.luau" or "tests" in path.parts:
        continue
    name = path.stem
    module_key = path.relative_to(root).as_posix()[:-5]
    parent = "root" if path.parent == root else f"folder_{path.parent.name}"
    text += f'\ndo local mod=Instance.new("ModuleScript"); mod.Name="{name}"; mod._moduleKey="{module_key}"; mod.Parent={parent} end\n'
    text += f'modules["{module_key}"] = function()\n' + path.read_text(encoding="utf-8") + "\nend\n"
text += f'\nlocal testTouch = {str("--touch" in sys.argv).lower()}\n'
text += '\nif testTouch then services.UserInputService.TouchEnabled=true; services.UserInputService.KeyboardEnabled=false; workspace.CurrentCamera.ViewportSize=Vector2.new(375,667) end\n'
text += '\nlocal musicGroup=Instance.new("SoundGroup"); musicGroup.Name="Music"; musicGroup.Parent=services.SoundService\n'
text += '\nlocal bootstrap = function()\n' + (root / "ClientBootstrap.client.luau").read_text(encoding="utf-8") + "\nend\n"
text += (root / "tests/ui_smoke_suffix.luau.txt").read_text(encoding="utf-8")
with tempfile.TemporaryDirectory() as td:
    test = pathlib.Path(td) / "ui_smoke.luau"
    test.write_text(text, encoding="utf-8")
    subprocess.run([sys.argv[1] if len(sys.argv) > 1 else "luau", str(test)], check=True)
