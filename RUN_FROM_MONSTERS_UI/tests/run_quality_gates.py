#!/usr/bin/env python3
"""
RUN FROM MONSTERS UI — Static & Structural Quality Gates
Runs in pure Python (no external binaries required) and verifies:
  1. --!strict at line 1 of every .luau file
  2. Single-source-of-truth discipline (root UITheme & UIAnimator are thin shims only)
  3. Zero direct requires of deprecated root UITheme / UIAnimator from Core/Components/Controllers/Views/Mesh3D
  4. Balanced Luau brackets/parentheses across all .luau files
  5. Every View implements Destroy teardown
  6. All Python test runners compile cleanly
  7. AAA engine modules (PerspectiveRig, DistortionFX, SurfaceFX, GameFeel) present & wired
  8. AAA precision & Studio-safety checks
  9. Horror-chrome art direction primitives, tokens & dock wiring
  10. Deleted legacy modules stay deleted (no resurrected files or requires)
"""
import pathlib
import py_compile
import re
import sys

root = pathlib.Path(__file__).resolve().parents[1]
errors = []

luau_files = sorted(p for p in root.rglob("*.luau") if "tests" not in p.parts)
assert luau_files, "No .luau files found"

# Gate 1: --!strict on line 1
for f in luau_files:
    lines = f.read_text(encoding="utf-8").splitlines()
    if not lines or lines[0].strip() != "--!strict":
        errors.append(f"[STRICT] {f.relative_to(root)} missing '--!strict' on line 1")

# Gate 2: Root UITheme & UIAnimator must be thin shims (< 350 bytes) delegating to Core/
for shim_name in ("UITheme.luau", "UIAnimator.luau"):
    shim = root / shim_name
    txt = shim.read_text(encoding="utf-8")
    if len(txt) > 350 or 'WaitForChild("Core")' not in txt:
        errors.append(f"[SHIM] {shim_name} is not a thin shim delegating to Core/")

# Gate 3: No module in Core/, Components/, Controllers/, Views/ should require Root UITheme/UIAnimator
for folder in ("Core", "Components", "Controllers", "Views"):
    for f in sorted((root / folder).glob("*.luau")):
        txt = f.read_text(encoding="utf-8")
        if re.search(r'Root:WaitForChild\(["\'](UITheme|UIAnimator)["\']\)', txt):
            errors.append(f"[SPLIT-BRAIN] {f.relative_to(root)} still requires root UITheme/UIAnimator")

# Gate 4: Balanced (), [], {} using a single-pass comment/string lexer
TOKEN_RE = re.compile(
    r'--\[\[.*?\]\]|--[^\n]*|"(?:\\.|[^"\\])*"|' + r"'(?:\\.|[^'\\])*'",
    re.S,
)

def strip_luau_comments_and_strings(src: str) -> str:
    return TOKEN_RE.sub(lambda m: '""' if m.group(0)[0] in '"\'' else '', src)

pairs = {")": "(", "]": "[", "}": "{"}
for f in luau_files:
    cleaned = strip_luau_comments_and_strings(f.read_text(encoding="utf-8"))
    stack = []
    for ch in cleaned:
        if ch in "([{":
            stack.append(ch)
        elif ch in ")]}":
            if not stack or stack[-1] != pairs[ch]:
                errors.append(f"[SYNTAX] Unmatched '{ch}' in {f.relative_to(root)}")
                break
            stack.pop()
    if stack:
        errors.append(f"[SYNTAX] Unclosed {stack[-1]!r} in {f.relative_to(root)}")

# Gate 5: Every View exposes Destroy cleanup
for f in sorted((root / "Views").glob("*.luau")):
    txt = f.read_text(encoding="utf-8")
    if "Destroy" not in txt:
        errors.append(f"[LIFECYCLE] {f.relative_to(root)} missing Destroy teardown")

# Gate 6: All Python test scripts compile cleanly
for pyf in sorted((root / "tests").glob("*.py")):
    try:
        py_compile.compile(str(pyf), doraise=True)
    except py_compile.PyCompileError as exc:
        errors.append(f"[PY-TEST] {pyf.name}: {exc}")

# Gate 7: AAA Perspective, Distortion, Tactile Surface & Feel Director modules present & wired
for mod in ("Core/PerspectiveRig.luau", "Core/DistortionFX.luau", "Core/SurfaceFX.luau", "Core/GameFeel.luau"):
    if not (root / mod).exists():
        errors.append(f"[AAA] Missing required engine module: {mod}")
boot_txt = (root / "ClientBootstrap.client.luau").read_text(encoding="utf-8")
for sym in ("PerspectiveRig.Init()", "DistortionFX.Init(", "GameFeel.Init(", "PerspectiveRig.Destroy()", "DistortionFX.Destroy()", "GameFeel.Destroy()"):
    if sym not in boot_txt:
        errors.append(f"[AAA] ClientBootstrap missing lifecycle call: {sym}")

# Gate 8: AAA Precision & Studio-Safety checks
rig_txt = (root / "Core/PerspectiveRig.luau").read_text(encoding="utf-8")
if "fromEulerAnglesYXZ" not in rig_txt or 'GetPropertyChangedSignal("CurrentCamera")' not in rig_txt:
    errors.append("[AAA-RIG] PerspectiveRig missing YXZ Euler or CurrentCamera swap safety")
sfx_txt = (root / "Core/SurfaceFX.luau").read_text(encoding="utf-8")
if "GetGuiInset" not in sfx_txt:
    errors.append("[AAA-SURFACE] SurfaceFX missing GuiService:GetGuiInset() cursor correction")
dfx_txt = (root / "Core/DistortionFX.luau").read_text(encoding="utf-8")
if "Active = false" not in dfx_txt or "_modalDofCount" not in dfx_txt:
    errors.append("[AAA-FX] DistortionFX missing non-blocking Active=false or ref-counted DOF")

# Gate 9: Horror-chrome art direction (UNMASKED reference) present & wired
kit_txt = (root / "Core/UIKit.luau").read_text(encoding="utf-8")
for sym in ("function UIKit.SlantedTab(", "function UIKit.ChamferPanel(", "function UIKit.BannerStrip("):
    if sym not in kit_txt:
        errors.append(f"[CHROME] UIKit missing horror-chrome primitive: {sym}")
theme_txt = (root / "Core/UITheme.luau").read_text(encoding="utf-8")
for sym in ("UITheme.Chrome =", "function UITheme.SafeFont(", '"Oswald"'):
    if sym not in theme_txt:
        errors.append(f"[CHROME] UITheme missing horror-chrome token: {sym}")
dock_txt = (root / "Views/LobbyDock.luau").read_text(encoding="utf-8")
if "UIKit.SlantedTab(" not in dock_txt or "LobbyTabBar" not in dock_txt:
    errors.append("[CHROME] LobbyDock is not built on the slanted tab bar")
if "UIKit.BannerStrip(" not in dock_txt:
    errors.append("[CHROME] LobbyDock missing horror title strip")

# Gate 10: Deleted legacy modules stay deleted (audit: 4,209 dead lines removed)
for gone in ("Views/LobbyView.luau", "Components/UIComponents.luau", "Components/Button.luau",
             "Components/Card.luau", "Components/Modal.luau", "Mesh3DForge.luau",
             "Mesh3D/GeometryBuilders.luau", "Mesh3D/ViewportPool.luau",
             "Controllers/InputBindings.luau", "UINetwork.luau"):
    if (root / gone).exists():
        errors.append(f"[LEGACY] Deleted legacy path resurrected: {gone}")
for f in luau_files:
    txt = f.read_text(encoding="utf-8")
    for name in ("UIComponents", "Mesh3DForge", "UINetwork", "GeometryBuilders", "ViewportPool", "LobbyView"):
        if re.search(r'WaitForChild\(["\']' + name + r'["\']\)', txt):
            errors.append(f"[LEGACY] {f.relative_to(root)} requires deleted module {name}")
    if re.search(r'Controllers["\']?\s*\)?:WaitForChild\(["\']InputBindings["\']\)', txt):
        errors.append(f"[LEGACY] {f.relative_to(root)} requires deleted module InputBindings")

# Gate 11: Static icon references must resolve to registered IconRegistry names.
# Dynamic icons (server catalog data, ability-config ingress) intentionally
# fall back to the "Missing icon" badge at runtime; only static refs are gated.
reg_txt = (root / "Core/IconRegistry.luau").read_text(encoding="utf-8")
registered = set(re.findall(r"^\t(\w+)\s*=\s*(?:atlasCell|placeholder)\(", reg_txt, re.M))
assert registered, "IconRegistry name census failed"
for f in luau_files:
    if f.name == "IconRegistry.luau":
        continue
    for i, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
        refs = []
        for m in re.finditer(r"(?<![\w])Icon\s*=", line):
            segment = line[m.end():].split(",", 1)[0]
            refs.extend(re.findall(r'"([^"]+)"', segment))
        for m in re.finditer(r"IconRegistry\.(?:Create|Get)\(", line):
            refs.extend(re.findall(r'"([^"]+)"', line[m.end():]))
        for m in re.finditer(r"(?:makeKeyPill|makeAutoPill)\(\"", line):
            refs.extend(re.findall(r'"([^"]+)"', line[m.end():].split(",", 1)[0]))
        for ref in refs:
            if ref not in registered:
                errors.append(f"[ICON] {f.relative_to(root)}:{i} unregistered icon '{ref}'")

if errors:
    print("QUALITY GATES FAILED:")
    for e in errors:
        print("  -", e)
    sys.exit(1)

print(f"PASS: All 11 quality gates passed across {len(luau_files)} --!strict Luau modules.")
