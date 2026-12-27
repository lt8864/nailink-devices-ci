#!/usr/bin/env bash
# Assemble the one-click install bundle for G7615 / G7615V2 / PT1570-R10-4GE.
# Usage: assemble-bundle.sh <version> <packages-dir> <cores-dir> <install-dir> <out-dir>
set -euo pipefail

VERSION="${1:?version required}"
PACKAGES_DIR="${2:?packages dir required}"
CORES_DIR="${3:?cores dir required}"
INSTALL_DIR="${4:?install dir required}"
OUT_DIR="${5:?out dir required}"

BUNDLE_NAME="nailink-${VERSION}-zte-g7615-g7615v2-pt1570"
STAGE_NAME="nailink-${VERSION}-devices"
STAGE="${OUT_DIR}/${STAGE_NAME}"
rm -rf "$STAGE"
mkdir -p "$STAGE/cores" "$OUT_DIR"

router_apk="${PACKAGES_DIR}/daed-router-${VERSION}-aarch64_cortex-a53.apk"
luci_apk="${PACKAGES_DIR}/luci-app-daed-router-${VERSION}.apk"
for f in "$router_apk" "$luci_apk"; do
  if [ ! -f "$f" ]; then
    echo "missing expected package: $f" >&2
    echo "packages dir contents:" >&2
    ls -la "$PACKAGES_DIR" >&2 || true
    exit 1
  fi
done
cp "$router_apk" "$luci_apk" "$STAGE/"

# Optional core archives (arm64 only; upstream also emits -source.tar.gz, skip those).
core_count=0
for f in "$CORES_DIR"/*-arm64.tar.gz; do
  [ -e "$f" ] || continue
  cp "$f" "$STAGE/cores/"
  core_count=$((core_count + 1))
done
if [ "$core_count" -lt 3 ]; then
  echo "expected at least 3 arm64 core archives (sing-box/extra/mihomo), found $core_count" >&2
  ls -la "$CORES_DIR" >&2 || true
  exit 1
fi

sed "s/__VERSION__/${VERSION}/g" "${INSTALL_DIR}/install.sh" > "${STAGE}/install.sh"
chmod +x "${STAGE}/install.sh"
sed "s/__VERSION__/${VERSION}/g" "${INSTALL_DIR}/README-安装说明.md" > "${STAGE}/README-安装说明.md"
grep -q "__VERSION__" "${STAGE}/install.sh" && { echo "version placeholder left in install.sh" >&2; exit 1; }
sh -n "${STAGE}/install.sh"

(cd "$STAGE" && find . -type f ! -name SHA256SUMS -print0 | sort -z | xargs -0 sha256sum > SHA256SUMS)
tar -czf "${OUT_DIR}/${BUNDLE_NAME}.tar.gz" -C "$OUT_DIR" "$STAGE_NAME"
cp "$router_apk" "$luci_apk" "$OUT_DIR/"
(cd "$OUT_DIR" && sha256sum "${BUNDLE_NAME}.tar.gz" "daed-router-${VERSION}-aarch64_cortex-a53.apk" "luci-app-daed-router-${VERSION}.apk" > SHA256SUMS-release.txt)

echo "bundle: ${OUT_DIR}/${BUNDLE_NAME}.tar.gz"
ls -lh "$OUT_DIR"
cat "${OUT_DIR}/SHA256SUMS-release.txt"
