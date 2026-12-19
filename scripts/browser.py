import json, pathlib, shutil
from pathlib import Path
out=Path("dist/Browser")
out.mkdir(parents=True,exist_ok=True)
shutil.copy("browser/Safari.html",out)
for family in ("chromium","firefox"):
    folder=out/family
    shutil.copytree("browser/chromium",folder,dirs_exist_ok=True)
    if family=="firefox":
        file=folder/"manifest.json"
        m=json.loads(file.read_text())
        del m["key"]
        m["background"]={"scripts":["worker.js"]}
        m["browser_specific_settings"]={"gecko":{"id":"udm@thiruvarankanm.github.io","strict_min_version":"121.0"}}
        file.write_text(json.dumps(m,indent=2))

