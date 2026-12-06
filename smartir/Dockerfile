ARG BUILD_FROM
FROM ${BUILD_FROM}

# SmartIR release pinned by version and checksum — bump both together with config.yaml `version`.
ARG SMARTIR_VERSION=1.18.1
ARG SMARTIR_SHA256=ae6628696f2b748939d0a8d12dec0dfceb4ddbe1d642e474f1746fb93b2850f0

# SmartIR 1.18.1 imports `async_track_state_change`, which Home Assistant 2026.12 removed, so its climate and fan
# platforms fail to load ("cannot import name") and no device appears. The name is imported but never used, so the
# patch only drops it from the import line. PATCH goes into the marker so homes that already have 1.18.1 get the
# patched copy (run.sh copies only when the marker differs). Bump PATCH with any further source change.
ARG SMARTIR_PATCH=ha2026.12

# Device code files live at the repo root (codes/), not inside custom_components. SmartIR looks for them in
# <component>/codes/<platform>/<code>.json and otherwise downloads from GitHub master (unpinned), so ship the
# same release's files too and nothing is fetched at runtime.
RUN set -eux; \
    curl -fsSL -o /tmp/smartir.tar.gz \
      "https://github.com/smartHomeHub/SmartIR/archive/refs/tags/${SMARTIR_VERSION}.tar.gz"; \
    echo "${SMARTIR_SHA256}  /tmp/smartir.tar.gz" | sha256sum -c -; \
    mkdir -p /tmp/src /opt/smartir; \
    tar -xzf /tmp/smartir.tar.gz -C /tmp/src --strip-components=1; \
    cp -a /tmp/src/custom_components/smartir /opt/smartir/smartir; \
    sed -i 's/import async_track_state_change, async_track_state_change_event/import async_track_state_change_event/' \
      /opt/smartir/smartir/climate.py /opt/smartir/smartir/fan.py; \
    if grep -rqw 'async_track_state_change' /opt/smartir/smartir/*.py; then echo 'SmartIR patch did not apply' >&2; exit 1; fi; \
    cp -a /tmp/src/codes /opt/smartir/smartir/codes; \
    test -f /opt/smartir/smartir/codes/climate/1000.json; \
    echo "${SMARTIR_VERSION}+codes+${SMARTIR_PATCH}" > /opt/smartir/smartir/.installed_by_addon; \
    rm -rf /tmp/src /tmp/smartir.tar.gz

COPY run.sh /run.sh
RUN chmod a+x /run.sh
CMD [ "/run.sh" ]
