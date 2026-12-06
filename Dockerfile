# Dedicated server image (ADR 0002). Runs the same project headless.
#   docker build -t leapingtiger-server .
#   docker run -p 7777:7777/udp leapingtiger-server
FROM debian:bookworm-slim

ARG GODOT_VERSION=4.7.2
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
 && rm -rf /var/lib/apt/lists/* \
 && ARCH=$(uname -m | sed 's/aarch64/arm64/') \
 && curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.${ARCH}.zip" \
 && unzip /tmp/godot.zip -d /tmp/godot \
 && mv /tmp/godot/Godot_v${GODOT_VERSION}-stable_linux.${ARCH} /usr/local/bin/godot \
 && rm -rf /tmp/godot /tmp/godot.zip \
 && useradd --create-home tiger \
 && mkdir /game && chown tiger /game

WORKDIR /game
COPY --chown=tiger . .
USER tiger
# Registers the global script classes; without it class_name lookups fail.
RUN godot --headless --import && test -f .godot/global_script_class_cache.cfg

EXPOSE 7777/udp
CMD ["godot", "--headless", "--path", "/game", "--", "--server", "--port", "7777"]
