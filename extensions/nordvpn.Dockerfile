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

RUN systemctl enable nordvpnd


FROM registry.fedoraproject.org/fedora:rawhide AS builder
ENV SYSEXT_NAME=nordvpn
COPY --from=downloader /rootfs /staging/
RUN test -x /staging/usr/bin/nordvpn && test -x /staging/usr/bin/nordvpnd

ADD --chmod=0755 https://raw.githubusercontent.com/jumpyvi/components/refs/heads/master/extensions/scripts/build-sysexts.sh /usr/local/bin/build-sysext
RUN build-sysext

FROM scratch
COPY --from=builder /*.raw.zst /
