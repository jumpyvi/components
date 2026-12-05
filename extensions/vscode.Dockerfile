FROM alpine:edge AS downloader
RUN apk add --no-cache curl tar
WORKDIR /downloads

# Get latest
RUN curl -fsSL -o vscode.tar.gz https://update.code.visualstudio.com/latest/linux-x64/stable

RUN mkdir -p /rootfs/usr/lib/vscode /rootfs/usr/bin && \
    tar -xzf vscode.tar.gz -C /rootfs/usr/lib/vscode --strip-components=1 && \
    ln -sf ../lib/vscode/bin/code /rootfs/usr/bin/code

COPY files/vscode/code.desktop /rootfs/usr/share/applications/code.desktop
COPY files/vscode/vscode.svg /rootfs/usr/share/icons/hicolor/scalable/apps/vscode.svg

RUN chown root:root /rootfs/usr/lib/vscode/chrome-sandbox && \
    chmod 4755 /rootfs/usr/lib/vscode/chrome-sandbox


FROM registry.fedoraproject.org/fedora:rawhide AS builder
ENV SYSEXT_NAME=vscode
COPY --from=downloader /rootfs /staging/

RUN --mount=type=bind,source=scripts/build-sysexts.sh,target=/usr/local/bin/build-sysexts.sh \
    /usr/local/bin/build-sysexts.sh

FROM scratch
COPY --from=builder /*.raw.zst /
