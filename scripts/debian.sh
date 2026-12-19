#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
arch=$(dpkg --print-architecture)
case "$arch" in
  amd64) label=x64 ;;
  arm64) label=arm64 ;;
  *) exit 1 ;;
esac
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
mkdir -p dist "$stage"/{DEBIAN,usr/bin,usr/lib/udm,usr/share/applications,usr/share/doc/udm}
install -m755 "${1:-target/release/udm}" "$stage/usr/lib/udm/udm"
install -m644 apps/portable/UDM.pyw "$stage/usr/lib/udm/UDM.pyw"
install -m644 apps/portable/README.md "$stage/usr/share/doc/udm/README.md"
ln -s ../lib/udm/udm "$stage/usr/bin/udm"
printf '%s\n' '#!/bin/sh' 'exec /usr/bin/python3 -I /usr/lib/udm/UDM.pyw "$@"' > "$stage/usr/bin/udm-desktop"
chmod 755 "$stage/usr/bin/udm-desktop"
printf '%s\n' '#!/bin/sh' 'exec /usr/bin/python3 -I /usr/lib/udm/UDM.pyw --browser "$@"' > "$stage/usr/lib/udm/udm-browser"
chmod 755 "$stage/usr/lib/udm/udm-browser"
version=$("$stage/usr/lib/udm/udm" --version | head -1 | awk '{print $NF}')
glibc=$(objdump -T "$stage/usr/lib/udm/udm" | grep -oE 'GLIBC_[0-9.]+' | sort -Vu | tail -1 | cut -d_ -f2)
cat > "$stage/DEBIAN/control" <<EOF
Package: universal-download-manager
Version: $version
Architecture: $arch
Maintainer: UDM Project <ThiruvarankanM@users.noreply.github.com>
Depends: python3 (>= 3.9), python3-tk, ca-certificates, libc6 (>= $glibc), libgcc-s1
Description: Universal Download Manager
 Desktop download queue and command line HTTP download engine.
EOF
cat > "$stage/usr/share/applications/udm.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Universal Download Manager
Exec=/usr/bin/udm-desktop
Icon=folder-download
Categories=Network;FileTransfer;
Terminal=false
EOF
chmod 755 "$stage"
dpkg-deb --root-owner-group --build "$stage" "dist/UDM-Linux-$label.deb"
