from pathlib import Path
import hashlib
import tarfile
import zipfile

root = Path(__file__).resolve().parents[1]
dist = root / "dist"
client = root / "apps/portable"
windows = root / ".build/windows/x86_64-pc-windows-gnu/release/udm.exe"
linux = root / ".build/linux-out/udm"
common = [client / "UDM.pyw", client / "README.md"]
assert (linux.parent / "UDM.pyw").read_bytes() == common[0].read_bytes()
archives = [dist / "UDM-macOS-arm64.dmg", dist / "UDM-Windows-x64-preview.zip",
            dist / "UDM-Linux-arm64-preview.tar.gz"]
with zipfile.ZipFile(archives[1], "w", compression=zipfile.ZIP_DEFLATED) as output:
    for file in [windows, *common]:
        output.write(file, "UDM/" + file.name)
with tarfile.open(archives[2], "w:gz") as output:
    for file in [linux, *common]:
        output.add(file, arcname="UDM/" + file.name)
with (dist / "SHA256SUMS").open("w") as sums:
    for file in archives:
        print(hashlib.sha256(file.read_bytes()).hexdigest(), "", file.name, file=sums)
