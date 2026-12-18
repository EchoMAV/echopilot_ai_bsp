#!/usr/bin/env python3
"""Check an EchoPilot AI parameter list saved after flashing ArduPilot.

    python check_params.py plane-4.6.3.param

Save the list from Mission Planner (CONFIG > Full Parameter List > Save),
ideally right after "Reset to Default" and a reboot, so every sensor ID was
written by the new firmware rather than left over from before.

PASS means every onboard sensor was detected on the expected bus. It does not
check that the readings are sensible; move the board and watch the HUD for that.
Exit code: 0 pass, 1 fail, 2 unusable file.
"""
import sys
from pathlib import Path

# Device IDs on the EchoPilot AI; the same in ArduPilot 4.5, 4.6 and 4.7
SENSORS = {
    "INS_ACC_ID": ("IMU 1", 3408138),
    "INS_ACC2_ID": ("IMU 2", 3408394),
    "INS_ACC3_ID": ("IMU 3", 3408162),
    "BARO1_DEVID": ("Barometer 1", 721698),
    "BARO2_DEVID": ("Barometer 2", 721458),
    "COMPASS_DEV_ID": ("Compass", 1114642),
}
CHIPS = {0x34: "ICM42688", 0x0B: "MS5611", 0x11: "RM3100"}
BUSES = {1: "I2C", 2: "SPI", 3: "DroneCAN", 4: "SITL", 5: "MSP", 6: "serial"}
# From defaults.parm: shows the board's own defaults were built in
DEFAULTS = {"SERIAL2_PROTOCOL": 2, "SERIAL2_BAUD": 500}
# A parameter only that vehicle has, checked in this order
VEHICLES = [("SURFACE_DEPTH", "Sub"), ("SAIL_ENABLE", "Rover"),
            ("TECS_TIME_CONST", "Plane"), ("ATC_RAT_RLL_P", "Copter")]
# Parameter names that changed between releases, newest first
RELEASES = [("MAV_SYSID", "4.7 or later"), ("GPS1_TYPE", "4.6"), ("GPS_TYPE", "4.5")]


def load(path):
    params = {}
    for line in Path(path).read_text(encoding="utf-8-sig").splitlines():
        parts = line.replace(",", " ").split()
        if len(parts) >= 2 and not line.startswith("#"):
            try:
                params[parts[0]] = float(parts[1])
            except ValueError:
                pass
    return params


def describe(dev_id):
    if dev_id is None:
        return "parameter missing"
    dev_id = int(dev_id)
    if dev_id == 0:
        return "not detected"
    chip = CHIPS.get(dev_id >> 16 & 0xFF, f"unknown chip 0x{dev_id >> 16 & 0xFF:02X}")
    bus = BUSES.get(dev_id & 7, "unknown bus")
    return f"{chip} on {bus}{dev_id >> 3 & 0x1F}, device {dev_id >> 8 & 0xFF}"


def first(params, table):
    return next((label for name, label in table if name in params), "unknown")


def main():
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    if not Path(sys.argv[1]).is_file():
        print(f"File not found: {sys.argv[1]}")
        return 2
    params = load(sys.argv[1])
    if len(params) < 100:
        print(f"Only {len(params)} parameters found; is this a full parameter list?")
        return 2

    print(f"{len(params)} parameters: {first(params, VEHICLES)}, "
          f"ArduPilot {first(params, RELEASES)}\n\nSensors")
    failed = 0
    for name, (label, want) in SENSORS.items():
        ok = params.get(name) == want
        failed += not ok
        print(f"  {'PASS' if ok else 'FAIL'}  {label:<12} {describe(params.get(name))}")
        if not ok:
            print(f"        expected     {describe(want)}")

    print("\nBoard defaults (a warning is fine if you changed these yourself)")
    for name, want in DEFAULTS.items():
        have = params.get(name)
        print(f"  {'ok  ' if have == want else 'WARN'}  {name} = {have if have is None else f'{have:g}'}")

    print(f"\nRESULT: {'PASS' if not failed else f'FAIL ({failed} sensor(s))'}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
