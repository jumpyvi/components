FROM debian:trixie AS downloader

RUN apt-get update && \
    apt-get install -y --no-install-recommends curl gpg ca-certificates binutils xz-utils zstd patchelf libsqlite3-0 && \
    curl -fsSL https://repo.nordvpn.com/gpg/nordvpn_public.asc | gpg --dearmor -o /usr/share/keyrings/nordvpn-archive-keyring.gpg && \
    echo "deb [signed-by=/usr/share/keyrings/nordvpn-archive-keyring.gpg arch=$(dpkg --print-architecture)] https://repo.nordvpn.com/deb/nordvpn/debian stable main" > /etc/apt/sources.list.d/nordvpn.list

WORKDIR /downloads

RUN apt-get update && \
    apt-get download nordvpn nordvpn-gui

RUN set -eux; \
    mkdir -p /rootfs /tmp/deb; \
    for deb in /downloads/*.deb; do \
    (cd /tmp/deb && ar x "$deb" && tar -xf data.tar.* -C /rootfs && rm -f *); \
    done

RUN set -eux; \
    mkdir -p /rootfs/usr/bin; \
    mv /rootfs/opt/nordvpn-gui /rootfs/usr/lib/nordvpn-gui; \
    cp -a /rootfs/usr/sbin/. /rootfs/usr/bin/; \
    rm -rf /rootfs/opt /rootfs/etc /rootfs/usr/sbin; \
    find /rootfs/usr/lib/systemd /rootfs/usr/share/applications -type f \
    -exec sed -i -e 's#/usr/sbin/#/usr/bin/#g' -e 's#/opt/nordvpn-gui#/usr/lib/nordvpn-gui#g' {} +; \
    ln -sfn ../lib/nordvpn-gui/nordvpn-gui /rootfs/usr/bin/nordvpn-gui

RUN set -eux; \
    install -D -m 0644 "$(readlink -f /usr/lib/$(arch)-linux-gnu/libsqlite3.so.0)" \
    /rootfs/usr/lib/nordvpn/libsqlite3.so.0; \
    ln -sf libsqlite3.so.0 /rootfs/usr/lib/nordvpn/libsqlite3.so; \
    patchelf --set-rpath /usr/lib/nordvpn \
    /rootfs/usr/bin/nordvpnd \
    /rootfs/usr/bin/nordvpn \
    /rootfs/usr/lib/nordvpn/nordfileshare \
    /rootfs/usr/lib/nordvpn/norduserd; \
    find /rootfs/usr/lib/nordvpn -maxdepth 1 -name '*.so' -type f \
    -exec patchelf --set-rpath /usr/lib/nordvpn {} +

RUN mkdir -p /rootfs/usr/lib/sysusers.d && \
    echo 'g nordvpn -' > /rootfs/usr/lib/sysusers.d/nordvpn.conf

FROM registry.fedoraproject.org/fedora:rawhide AS builder
ENV SYSEXT_NAME=nordvpn
RUN dnf install -y --setopt=install_weak_deps=False erofs-utils gawk selinux-policy-targeted systemd zstd
COPY --from=downloader /rootfs /staging/
RUN set -eux; \
    V=$(date -u +%Y%m%d%H%M%S); \
    SYSEXT_ARCH=$(systemd-analyze architectures | awk '/native/ {print $1}'); \
    test -n "$SYSEXT_ARCH"; \
    N=${SYSEXT_NAME}_${V}_${SYSEXT_ARCH}; \
    mkdir -p /staging/usr/lib/extension-release.d; \
    printf 'ID=_any\nARCHITECTURE=%s\n' "$SYSEXT_ARCH" > /staging/usr/lib/extension-release.d/extension-release.$N; \
    test -x /staging/usr/bin/nordvpn && test -x /staging/usr/bin/nordvpnd; \
    mkfs.erofs --all-root --file-contexts=/etc/selinux/targeted/contexts/files/file_contexts /$N.raw /staging; \
    zstd -7 /$N.raw

FROM scratch
COPY --from=builder /*.raw.zst /
