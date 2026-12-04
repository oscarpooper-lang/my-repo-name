#!/usr/bin/env python3
"""Run from the project folder: python3 tests/run_marketplace_test.py /path/to/luau"""
import pathlib
import subprocess
import sys
import tempfile
root = pathlib.Path(__file__).resolve().parents[1]
parts = [root / 'tests/marketplace_prefix.luau.txt', root / 'Controllers/MarketplaceController.luau', root / 'tests/marketplace_suffix.luau.txt']
source = '\n'.join(p.read_text(encoding='utf-8') for p in parts)
with tempfile.TemporaryDirectory() as td:
    test = pathlib.Path(td) / 'marketplace_combined.luau'
    test.write_text(source, encoding='utf-8')
    subprocess.run([sys.argv[1] if len(sys.argv) > 1 else 'luau', str(test)], check=True)
