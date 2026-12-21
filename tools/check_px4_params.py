#!/usr/bin/env python3
"""Check PX4 on the EchoPilot AI after flashing.

    python3 tools/check_px4_params.py px4-1.18.0.params [sensors.txt]

Give it the parameter file saved from QGroundControl (Configure > Parameters >
Tools > Save to file; older versions call Configure "Vehicle Setup"). PX4 records a sensor's ID in CAL_*_ID only once that sensor
is calibrated, so after a parameter reset the IDs may all be 0. In that case also
save the output of `sensors status` from QGroundControl's MAVLink Console
(Analyze > MAVLink Console) to a text file and pass it as the second file:
it lists every detected sensor without calibration.

PASS means every onboard sensor was found on its expected bus. It does not check
that the readings are sensible; move the board and watch the HUD for that.
Exit code: 0 pass, 1 fail, 2 unusable file.
"""
import re
import sys
from pathlib import Path

# PX4 device ID: bits 0-2 bus type, 3-7 bus, 8-15 address, 16-23 device type
BUS_TYPES = {1: "I2C", 2: "SPI", 3: "DroneCAN"}
CHIPS = {0x26: "ICM42688P", 0x3D: "MS5611", 0x07: "RM3100", 0x06: "IST8310"}  # src/drivers/drv_sensor.h


def px4_spi_id(chip, bus, address):
    """ID PX4 gives an onboard SPI sensor; a second device of the same type on a bus gets address 1."""
    return chip << 16 | address << 8 | bus << 3 | 2


# From the board's src/spi.cpp; seen on hardware with PX4 1.17.0 and 1.18.0
ONBOARD = [
    ("IMU 1", px4_spi_id(0x26, 1, 0)),
    ("IMU 2", px4_spi_id(0x26, 1, 1)),
    ("IMU 3", px4_spi_id(0x26, 4, 0)),
    ("Barometer 1", px4_spi_id(0x3D, 4, 0)),
    ("Barometer 2", px4_spi_id(0x3D, 6, 0)),
    ("Compass", px4_spi_id(0x07, 2, 0)),
]

# From the board's init/rc.board_defaults: shows the board's own defaults were built in
DEFAULTS = {
    "SENS_EN_THERMAL": 1, "MAV_1_CONFIG": 102, "SER_TEL2_BAUD": 500000,
    "BAT1_V_CHANNEL": 16, "BAT1_I_CHANNEL": 17, "BAT2_V_CHANNEL": 14, "BAT2_I_CHANNEL": 15,
}

# Parameters that exist only when fixed-wing position control is built in (1.17 and 1.18)
FW_POSITION_MARKERS = ["FW_T_THR_DAMPING", "FW_GND_SPD_MIN"]

MAV_TYPES = {1: "fixed wing", 2: "quadrotor", 10: "ground rover", 12: "submarine",
             13: "hexarotor", 14: "octorotor", 19: "VTOL tailsitter", 20: "VTOL tiltrotor",
             21: "VTOL standard", 22: "VTOL"}


def load_params(path):
    """QGroundControl .params lines are: vehicle, component, name, value, type."""
    params = {}
    for line in Path(path).read_text(encoding="utf-8-sig", errors="replace").splitlines():
        if line.startswith("#"):
            continue
        parts = line.replace(",", " ").split()
        if len(parts) >= 4 and parts[0].isdigit() and parts[1].isdigit():
            name, value = parts[2], parts[3]
        elif len(parts) >= 2:
            name, value = parts[0], parts[1]
        else:
            continue
        try:
            params[name] = float(value)
        except ValueError:
            pass
    return params


def describe(dev_id):
    """'ICM42688P on SPI1, device 0' for a known sensor ID, else None."""
    bus_type = BUS_TYPES.get(dev_id & 7)
    chip = CHIPS.get(dev_id >> 16 & 0xFF)
    if bus_type is None or chip is None or dev_id >> 24:
        return None
    return f"{chip} on {bus_type}{dev_id >> 3 & 0x1F}, device {dev_id >> 8 & 0xFF}"


def ids_from_params(params):
    """Sensor IDs recorded in CAL_ACCn_ID, CAL_GYROn_ID, CAL_BAROn_ID and CAL_MAGn_ID."""
    return {int(v) for n, v in params.items() if re.fullmatch(r"CAL_(ACC|GYRO|BARO|MAG)\d_ID", n) and v}


def ids_from_status(path):
    """Sensor IDs printed (in decimal) by `sensors status`."""
    text = Path(path).read_text(encoding="utf-8-sig", errors="replace")
    return {int(n) for n in re.findall(r"\b\d{5,9}\b", text) if describe(int(n))}


def main():
    if len(sys.argv) not in (2, 3):
        print(__doc__)
        return 2
    for path in sys.argv[1:]:
        if not Path(path).is_file():
            print(f"File not found: {path}")
            return 2
    params = load_params(sys.argv[1])
    if len(params) < 100:
        print(f"Only {len(params)} parameters found; is this a full PX4 parameter file?")
        return 2
    if "SYS_AUTOSTART" not in params:
        print("Not a PX4 parameter file (no SYS_AUTOSTART). For ArduPilot use check_params.py.")
        return 2

    mav = params.get("MAV_TYPE")
    vehicle = MAV_TYPES.get(int(mav), f"MAV_TYPE {mav:g}") if mav is not None else "unknown"
    print(f"{len(params)} parameters; vehicle type: {vehicle}; airframe SYS_AUTOSTART = "
          f"{params.get('SYS_AUTOSTART', float('nan')):g}")

    if len(sys.argv) == 3:
        found, source = ids_from_status(sys.argv[2]), "sensors status"
    else:
        found, source = ids_from_params(params), "calibration IDs"

    print(f"\nSensors (from {source})")
    failed = 0
    for label, dev_id in ONBOARD:
        ok = dev_id in found
        failed += not ok
        print(f"  {'PASS' if ok else 'FAIL'}  {label:<12} {describe(dev_id)}  ({dev_id})")
    for dev_id in sorted(found - {i for _, i in ONBOARD}):
        print(f"  info  other        {describe(dev_id) or 'unknown sensor'}  ({dev_id})")
    if failed and source == "calibration IDs" and not found:
        print("\n  No sensor IDs in the parameters: the sensors may simply be uncalibrated.\n"
              "  Save `sensors status` from the MAVLink Console and pass it as a second file.")

    print("\nFixed-wing position control")
    # PX4 only sends parameters that a running module has read, so with no airframe
    # (SYS_AUTOSTART 0) the fixed-wing modules never start and their parameters are absent.
    no_airframe = params.get("SYS_AUTOSTART", 0) == 0
    present = [p for p in FW_POSITION_MARKERS if p in params]
    if present:
        print(f"  ok    built in ({', '.join(present)})")
    elif no_airframe:
        print("  ??    unknown: no airframe selected, so PX4 does not send these parameters.")
        print("        Select a fixed-wing airframe and save the parameters again to check.")
    else:
        print(f"  WARN  missing (none of {', '.join(FW_POSITION_MARKERS)})")

    print("\nBoard defaults (a warning is fine if you changed these yourself)")
    for name, want in DEFAULTS.items():
        have = params.get(name)
        if have is None and name.endswith("_I_CHANNEL") and name.replace("_I_", "_V_") in params:
            # 1.18 boot log: "Parameter BATn_I_CHANNEL not found"; the default no longer applies.
            print(f"  ok    {name} gone in 1.18 (channel now fixed by board_config.h: 17 and 15 on this board, matching)")
            continue
        if have is None and no_airframe:
            print(f"  ??    {name} not sent (unused with no airframe); check with: param show {name}")
            continue
        print(f"  {'ok  ' if have == want else 'WARN'}  {name} = {have if have is None else f'{have:g}'}")

    print(f"\nRESULT: {'PASS' if not failed else f'FAIL ({failed} sensor(s))'}")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
