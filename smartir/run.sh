#!/usr/bin/env bash
# 1. Copy SmartIR into /homeassistant/custom_components/smartir, atomically.
#    A folder without our marker was installed by hand (HACS etc.) — leave it alone.
# 2. If the home server put its infrared devices in the `devices_yaml` option (base64 of a YAML package), write them to
#    /homeassistant/packages/homeby_ir.yaml and make sure configuration.yaml loads that folder as packages.
#    Only that one file is ours; hand-written SmartIR entries elsewhere are never touched.
set -euo pipefail

TARGET_ROOT=/homeassistant/custom_components
TARGET="${TARGET_ROOT}/smartir"
SOURCE=/opt/smartir/smartir
MARKER=.installed_by_addon
CONFIG=/homeassistant/configuration.yaml
PACKAGES_DIR=/homeassistant/packages
DEVICES_FILE="${PACKAGES_DIR}/homeby_ir.yaml"
PACKAGES_LINE="  packages: !include_dir_named packages"

copy_smartir() {
  if [ -d "${TARGET}" ] && [ ! -f "${TARGET}/${MARKER}" ]; then
    echo "[smartir] ${TARGET} was not installed by this add-on — leaving it untouched"
    return 0
  fi
  if [ -f "${TARGET}/${MARKER}" ] && cmp -s "${TARGET}/${MARKER}" "${SOURCE}/${MARKER}"; then
    echo "[smartir] $(cat "${SOURCE}/${MARKER}") already in place"
    return 0
  fi
  mkdir -p "${TARGET_ROOT}"
  local stage old
  stage="$(mktemp -d "${TARGET_ROOT}/.smartir.new.XXXXXX")"
  cp -a "${SOURCE}/." "${stage}/"
  if [ -d "${TARGET}" ]; then
    old="${TARGET_ROOT}/.smartir.old.$$"
    mv "${TARGET}" "${old}"
    mv "${stage}" "${TARGET}"
    rm -rf "${old}"
  else
    mv "${stage}" "${TARGET}"
  fi
  echo "[smartir] installed $(cat "${TARGET}/${MARKER}") — restart Home Assistant to load it"
}

# configuration.yaml must load packages/ — add the one line if it is missing. Exit non-zero (add-on state "error") when an
# existing setup cannot be extended safely, so the home server does not report the devices as applied.
ensure_packages_line() {
  [ -f "${CONFIG}" ] || { echo "[smartir] ${CONFIG} missing"; return 1; }
  if grep -Eq '^[[:space:]]+packages:[[:space:]]*!include_dir_(merge_)?named[[:space:]]+packages[[:space:]]*$' "${CONFIG}"; then
    return 0
  fi
  if grep -Eq '^[[:space:]]+packages:' "${CONFIG}"; then
    echo "[smartir] configuration.yaml already has a different packages setting — not changing it"
    return 1
  fi
  [ -f "${CONFIG}.before-homeby-ir" ] || cp "${CONFIG}" "${CONFIG}.before-homeby-ir"
  if grep -Eq '^homeassistant:[[:space:]]*$' "${CONFIG}"; then
    # Put the line under homeassistant:, indented like the first child already there (2 spaces when it has none).
    local tmp
    tmp="$(mktemp "${CONFIG}.XXXXXX")"
    awk '
      !done && seen && NF && $0 !~ /^[[:space:]]*#/ {
        match($0, /^[ ]*/); pad = substr($0, 1, RLENGTH); if (pad == "") pad = "  "
        print pad "packages: !include_dir_named packages"; done = 1
      }
      { print }
      /^homeassistant:[[:space:]]*$/ { seen = 1 }
      END { if (seen && !done) print "  packages: !include_dir_named packages" }
    ' "${CONFIG}" > "${tmp}"
    mv "${tmp}" "${CONFIG}"
  elif grep -Eq '^homeassistant:' "${CONFIG}"; then
    echo "[smartir] configuration.yaml has an inline homeassistant: value — not changing it"
    return 1
  else
    printf '\nhomeassistant:\n%s\n' "${PACKAGES_LINE}" >> "${CONFIG}"
  fi
  echo "[smartir] added the packages line to configuration.yaml"
}

write_devices() {
  local encoded tmp
  encoded="$(jq -r '.devices_yaml // ""' /data/options.json 2>/dev/null || true)"
  [ -n "${encoded}" ] || return 0
  mkdir -p "${PACKAGES_DIR}"
  tmp="$(mktemp "${PACKAGES_DIR}/.homeby_ir.XXXXXX")"
  if ! printf '%s' "${encoded}" | base64 -d > "${tmp}"; then
    rm -f "${tmp}"
    echo "[smartir] devices_yaml is not base64"
    return 1
  fi
  if [ -f "${DEVICES_FILE}" ] && cmp -s "${tmp}" "${DEVICES_FILE}"; then
    rm -f "${tmp}"
    echo "[smartir] infrared devices already in place"
  else
    mv "${tmp}" "${DEVICES_FILE}"
    echo "[smartir] wrote infrared devices to ${DEVICES_FILE} — restart Home Assistant to load them"
  fi
  ensure_packages_line
}

copy_smartir
write_devices
