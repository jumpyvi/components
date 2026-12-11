#!/usr/bin/env bash
set -euxo pipefail

: "${SYSEXT_NAME:?SYSEXT_NAME must be set}"

dnf install -y --setopt=install_weak_deps=False \
    erofs-utils gawk selinux-policy-targeted systemd zstd

V=$(date -u +%Y%m%d%H%M%S)
SYSEXT_ARCH=$(systemd-analyze architectures | awk '/native/ {print $1}')
test -n "$SYSEXT_ARCH"

N="${SYSEXT_NAME}_${V}_${SYSEXT_ARCH}"
mkdir -p /staging/usr/lib/extension-release.d
printf 'ID=_any\nARCHITECTURE=%s\nEXTENSION_RELOAD_MANAGER=1\n' "$SYSEXT_ARCH" \
    > "/staging/usr/lib/extension-release.d/extension-release.${N}"

mkfs.erofs --all-root \
    --file-contexts=/etc/selinux/targeted/contexts/files/file_contexts \
    "/${N}.raw" /staging
zstd -7 "/${N}.raw"
