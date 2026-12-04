FROM docker.io/library/alpine:latest

RUN apk add --no-cache syncthing

EXPOSE 8384 22000/tcp 22000/udp 21027/udp

ENTRYPOINT ["syncthing", "--home=/var/syncthing/config", "--gui-address=0.0.0.0:8384"]
