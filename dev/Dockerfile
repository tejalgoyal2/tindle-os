# Runs the official KOReader Linux build on a virtual screen, for looking at Tindle without the Kindle.
FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    xvfb xdotool x11-apps imagemagick ca-certificates curl procps \
    libsdl3-0 libsdl2-2.0-0 libgl1-mesa-dri libgles2 libegl1 fonts-noto-core \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /ko
