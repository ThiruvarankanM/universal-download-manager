#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/linux-out
docker --context colima-udm-validation run --init --rm -v "$PWD:/src:ro" -v "$PWD/.build/linux-out:/out" -v udm-rust:/cargo -w /src -e CARGO_HOME=/cargo -e CARGO_TARGET_DIR=/cargo/target rust:1.100.0 bash -ec '
apt-get update -qq
apt-get install -qq -y python3-tk xvfb xauth
cargo test --locked
cargo build --release --locked
cp /cargo/target/release/udm apps/portable/UDM.pyw /out/
mkdir -p /tmp/pkg
cp -R scripts apps /tmp/pkg/
(cd /tmp/pkg && bash scripts/debian.sh /out/udm && cp dist/*.deb /out/)
python3 tests/integration.py /out/udm
cd /out
Xvfb :92 -screen 0 1280x800x24 -nolisten tcp &
sleep 1
DISPLAY=:92 timeout 45 python3 -u /src/tests/portable.py
dpkg -i UDM-Linux-arm64.deb
DISPLAY=:92 timeout 30 udm-desktop --self-test
udm --version
dpkg -r universal-download-manager
test ! -e /usr/bin/udm-desktop
echo PASS Linux installer
'
