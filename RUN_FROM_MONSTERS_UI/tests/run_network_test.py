#!/usr/bin/env python3
"""Run from the project folder: python3 tests/run_network_test.py /path/to/luau"""
import pathlib
import subprocess
import sys
import tempfile

root = pathlib.Path(__file__).resolve().parents[1]
chunks = [
    (root / 'tests/network_prefix.luau.txt').read_text(encoding='utf-8'),
    (root / 'Core/Trove.luau').read_text(encoding='utf-8'),
    '\nend\nlocal function loadStore()\n',
    (root / 'Core/UIStore.luau').read_text(encoding='utf-8'),
    '\nend\nlocal function loadBridge()\n',
    (root / 'GameBridge.luau').read_text(encoding='utf-8'),
    (root / 'tests/network_suffix.luau.txt').read_text(encoding='utf-8'),
]
source = '\n'.join(chunks)
with tempfile.TemporaryDirectory() as td:
    test = pathlib.Path(td) / 'network_combined.luau'
    test.write_text(source, encoding='utf-8')
    subprocess.run([sys.argv[1] if len(sys.argv) > 1 else 'luau', str(test)], check=True)
