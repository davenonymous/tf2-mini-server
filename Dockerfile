# syntax=docker/dockerfile:1
# Copyright 2026 davenonymous
#
# tf2-mini-server: ghcr.io/melkortf/tf2-sourcemod/i386 without the files a
# dedicated server does not read (model render data, shaders, the navigation
# meshes of maps it does not have, steamcmd), with koth_product_final and
# pl_bloodwater added, in a single fresh layer.
#
#   base    the melkortf image as published
#   maps    the maps added to the base image's cp_badlands
#   strip   copies the base image's file system and the maps to /rootfs,
#           unpacks its tf2_misc and hl2_misc VPK archives into loose files
#           without those files (scripts/strip-vpks.py), deletes the
#           archives, removes steamcmd and adds mini-entrypoint.sh
#   final   FROM scratch with /rootfs as its only layer and the base image's
#           configuration set again, which FROM scratch does not inherit
#
# Build:  docker build -t tf2-mini-server .
# CI passes BASE_IMAGE pinned to a digest; the label
# org.opencontainers.image.base.name records it, so a scheduled build can tell
# whether the base image changed.

ARG BASE_IMAGE=ghcr.io/melkortf/tf2-sourcemod/i386:latest

FROM ${BASE_IMAGE} AS base

# -------------------------------------------------------------------- maps
# Maps added to the base image's cp_badlands. The checksums are those of the
# maps of the current TF2 release: after a game update that changes one of
# them, its ADD fails until the checksum is updated.
FROM scratch AS maps

ARG MAPS_URL=https://fastdl.serveme.tf/maps
ADD --checksum=sha256:f36ce3d43377cc786821c43e44ccc88ee9549b7cb30d6e793d316134c6b59b03 ${MAPS_URL}/koth_product_final.bsp /maps/koth_product_final.bsp
ADD --checksum=sha256:1fe75bd9557ea29fc460cc4a750c2f3e96177d5cb6a133393f885cbe40586b27 ${MAPS_URL}/pl_bloodwater.bsp /maps/pl_bloodwater.bsp

# ------------------------------------------------------------------- strip
FROM python:3-slim AS strip

ARG SERVER_DIR=/rootfs/home/tf2/server

COPY --from=base / /rootfs/
COPY --from=maps --chown=1000:1000 --chmod=644 /maps/ ${SERVER_DIR}/tf/maps/
COPY scripts/strip-vpks.py /usr/local/bin/strip-vpks.py
COPY --chmod=755 scripts/mini-entrypoint.sh /rootfs/home/tf2/server/mini-entrypoint.sh
# Keeps the navigation meshes of the maps in tf/maps.
RUN set -e; \
    keep=""; for bsp in "${SERVER_DIR}"/tf/maps/*.bsp; do keep="${keep} --keep-nav $(basename "${bsp}" .bsp)"; done; \
    python3 /usr/local/bin/strip-vpks.py ${keep} \
      "${SERVER_DIR}/tf/tf2_misc_dir.vpk" "${SERVER_DIR}/hl2/hl2_misc_dir.vpk"
# steamcmd only runs the update at start, which srcds_run skips with a warning
# when it is missing. ~/.steam/sdk32 pointed into it; the server's own bin has
# a steamclient.so of its own, which the server loads instead. The steamcmd
# installation of root (left by melkortf's build) is not used at all.
RUN rm -rf /rootfs/home/tf2/.local/share/Steam/steamcmd \
           /rootfs/root/.local/share/Steam /rootfs/root/.steam \
 && ln -sfn /home/tf2/server/bin /rootfs/home/tf2/.steam/sdk32 \
 && chown -h 1000:1000 /rootfs/home/tf2/.steam/sdk32

# ------------------------------------------------------------------- final
FROM scratch AS final

ARG BASE_IMAGE
LABEL org.opencontainers.image.source=https://github.com/davenonymous/tf2-mini-server \
      org.opencontainers.image.description="Dedicated TF2 server for tests: melkortf/tf2-sourcemod without client-only files, with koth_product_final and pl_bloodwater added" \
      org.opencontainers.image.base.name=${BASE_IMAGE}

COPY --from=strip /rootfs/ /

# The configuration of the base image (melkortf/tf2-servers 4.1.11), except for
# the entrypoint: mini-entrypoint.sh downloads the maps of EXTRA_MAPS, then runs
# the base image's entrypoint.sh.
ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    USER=tf2 \
    HOME=/home/tf2 \
    LANG=en_US.UTF-8 \
    LANGUAGE=en_US:en \
    SRCDS_EXEC=srcds_run \
    SERVER_DIR=/home/tf2/server \
    APP_ID=232250 \
    IP=0.0.0.0 \
    PORT=27015 \
    CLIENT_PORT=27016 \
    STEAM_PORT=27018 \
    STV_PORT=27020 \
    SERVER_TOKEN= \
    ENABLE_FAKE_IP=0 \
    RCON_PASSWORD=123456 \
    SERVER_HOSTNAME="A Team Fortress 2 server" \
    SERVER_PASSWORD= \
    STV_NAME="Source TV" \
    STV_TITLE="A Team Fortress 2 server Source TV" \
    STV_PASSWORD= \
    DOWNLOAD_URL=https://fastdl.serveme.tf/
USER tf2
WORKDIR /home/tf2/server
SHELL ["/bin/bash", "-o", "pipefail", "-c"]
EXPOSE 27015/tcp 27015/udp 27020/udp
HEALTHCHECK --interval=30s --timeout=30s --start-period=20s --retries=3 CMD ["./healthcheck.sh"]
ENTRYPOINT ["./mini-entrypoint.sh"]
CMD ["+sv_pure", "1", "+map", "cp_badlands", "+maxplayers", "24"]
