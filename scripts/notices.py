"""Collect license texts for the locked Rust packages on one target."""
import json
from pathlib import Path
import subprocess
import sys

target = sys.argv[1]
metadata = json.loads(subprocess.check_output([
    "cargo","metadata","--format-version=1","--locked","--filter-platform",target]))
texts = {}
for package in metadata["packages"]:
    if package["name"]=="udm":
        continue
    root = Path(package["manifest_path"]).parent
    files = [p for p in sorted(root.iterdir())
             if p.is_file() and p.name.upper().startswith(("LICENSE","COPYING","NOTICE","LICENCE"))]
    if not files and package["name"] in ("objc2","block2","dispatch2","objc2-encode"):
        files = [Path("notices/objc2.md")]
    if not files:
        raise RuntimeError("Review missing notices for "+package["name"])
    label = f'{package["name"]} {package["version"]}   {package["license"]}'
    for file in files:
        content = file.read_text(encoding="utf-8",errors="replace").strip()
        if content:
            texts.setdefault(content,[]).append(label)
print("Rust dependency notices for UDM on",target)
for content,labels in texts.items():
    print("\n"+"="*70)
    print(*labels,sep="\n")
    print("\n"+content)
