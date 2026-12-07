#!/bin/sh
# Patches a SmartIR 1.18.1 component folder so it keeps working on current Home Assistant. Run at image build time on
# the freshly unpacked copy: `sh patch-smartir.sh <folder holding climate.py>`. Fails (exit 1) if a patch did not apply,
# so a changed upstream file stops the build instead of shipping a broken integration.
#
# 1. Home Assistant 2026.12 removed `async_track_state_change`. SmartIR imports it in climate.py and fan.py but never
#    calls it, so the import fails ("cannot import name") and no climate or fan appears. Drop it from the import line.
# 2. Home Assistant 2026.12 renamed the climate properties temperature_unit, current_temperature and
#    target_temperature to native_*. The old names still work with a warning until 2027.11, then stop. Rename
#    SmartIR's three definitions, and on an older Home Assistant that has no native_* names yet, alias the old names
#    back to them so it still reads the values.
set -eu
dir="$1"

sed -i 's/import async_track_state_change, async_track_state_change_event/import async_track_state_change_event/' \
  "${dir}/climate.py" "${dir}/fan.py"
if grep -qw 'async_track_state_change' "${dir}/climate.py" "${dir}/fan.py"; then
  echo 'SmartIR patch 1 (removed import) did not apply' >&2
  exit 1
fi

for name in temperature_unit current_temperature target_temperature; do
  if [ "$(grep -c "^    def ${name}(self):" "${dir}/climate.py")" != 1 ]; then
    echo "SmartIR patch 2 expected one definition of ${name} in climate.py" >&2
    exit 1
  fi
  sed -i "s/^    def ${name}(self):/    def native_${name}(self):/" "${dir}/climate.py"
done
cat >> "${dir}/climate.py" <<'EOF'


# Added by the home server's SmartIR add-on: Home Assistant before 2026.12 reads the old property names.
if not hasattr(ClimateEntity, "native_temperature_unit"):
    SmartIRClimate.temperature_unit = SmartIRClimate.native_temperature_unit
    SmartIRClimate.current_temperature = SmartIRClimate.native_current_temperature
    SmartIRClimate.target_temperature = SmartIRClimate.native_target_temperature
EOF
