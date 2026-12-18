# EchoPilot AI ArduPilot notes

Work by Sparx Engineering, December 2026. AI-assisted (Claude, from Anthropic); every change and hardware test was reviewed and run by a Sparx engineer.

## What changed in this branch

| Change | Why |
|---|---|
| `hwdef.dat` split into `hwdef-common.dat`, `hwdef.dat` (4.7 and later) and `hwdef-4.5-4.6.dat` | ArduPilot 4.7 renamed two things the board uses, and 4.6 and 4.7 each reject the other's name: the external compass probing define (`HAL_PROBE_EXTERNAL_I2C_COMPASSES` became `AP_COMPASS_PROBING_ENABLED`) and the barometer driver (`MS56XX` became `MS5611`). No single file builds on both. |
| `define AP_NOTIFY_GPIO_LED_2_ENABLED 1` added | From ArduPilot 4.6 on, the red and blue status LEDs are never driven without it. Confirmed on hardware: with it they blink; without it only green is lit. Harmless in 4.5. |
| `define BOARD_PWM_COUNT_DEFAULT 8` removed | ArduPilot 4.7 rejects it, and 4.5 and 4.6 don't read it. |
| `install_ardupilot.sh` picks the hwdef for the ArduPilot version | Reads `ArduCopter/version.h` in the target tree. Refuses releases older than 4.5, which were not tested. It now exits with an error code when the path is wrong. |
| `build_ardupilot_docker.sh` added | Builds any listed release in a container; no native Ubuntu 22.04 install needed. |
| `tools/check_params.py` added | Checks a saved parameter list for the onboard sensors and board defaults. |

Everything else in the board definition is unchanged: `hwdef-common.dat` holds the rest of the original `hwdef.dat` line for line, including its comments. `hwdef-bl.dat`, `defaults.parm` and the prebuilt bootloader are unchanged.

## Hardware tests

Tested on one revision 1B board. For each build: flash it, reset all parameters to default, reboot, confirm the vehicle and version, tilt and rotate the board in Mission Planner, then save the full parameter list and run `tools/check_params.py`.

| Vehicle | 4.5.7 | 4.6.3 | 4.7.3 |
|---|---|---|---|
| Plane | Pass | Pass | Pass |
| Copter | Pass | Pass | Pass |
| Rover | Pass | Pass | Pass |
| Sub | Pass | not built | Pass |

Plane 4.6.2 built from the original single `hwdef.dat` reproduced the behaviour of the shipped firmware. In every build all six onboard sensors were detected (three ICM42688 IMUs, two MS5611 barometers, RM3100 compass) and the defaults from `defaults.parm` were applied. On Plane 4.6.3 the IO coprocessor responded and all 16 PWM outputs were configured.

Not yet tested: PWM output signals, battery inputs, CAN peripherals and external I2C devices. The test board's compass is detected but returns no data, most likely because the board went through HALT testing; it needs checking on another board.

The tests used the same board definition as this branch, kept in separate files outside the repo; the generated `hwdef-common.dat` matches it line for line. The Docker script in this branch has been used to build every listed release, but those exact `.apj` files have not been flashed.

## Questions for EchoMAV

These are left as they were; each needs your call.

1. **Battery pins:** `hwdef.dat` sets `HAL_BATT_VOLT_PIN 0`, `HAL_BATT_CURR_PIN 1`, `HAL_BATT2_VOLT_PIN 2` and `HAL_BATT2_CURR_PIN 3`, but on the STM32H743 PA0 to PA3 are ADC channels 16, 17, 14 and 15. `defaults.parm` sets the right values, which hides the problem as long as those defaults are applied.
2. **Battery 2 scaling:** battery 1 has `HAL_BATT_VOLT_SCALE 18.0` and `HAL_BATT_CURR_SCALE 24.0`; battery 2 has no scaling.
3. **Battery monitors** are off by default (`BATT_MONITOR 0`).
4. **Compass bus speed:** the RM3100 is set to 2 MHz / 8 MHz. Every upstream ArduPilot board with this chip uses 1 MHz / 1 MHz. Slowing it did not fix the test board's compass, so this is a difference from upstream, not a known fault.
5. **Bootloader chip selects:** `hwdef-bl.dat` defines no SPI chip-select pins, so they are not held inactive while the bootloader runs. 94 of 99 upstream H743 bootloaders define them.

## Changes in ArduPilot to plan for

- **Features dropped on 2 MB boards in 4.7:** 4.7 builds external AHRS (`EAHRS_*`), generator support (`GEN_*`) and KDE CAN ESCs (`KDE_*`) only for boards with more than 2 MB of flash. The EchoPilot AI has 2 MB, so these are in 4.6.3 and missing from 4.7.3. Anyone who needs them must build 4.7 with a custom feature selection.
- **Renamed parameters:** 4.6 renamed the GPS parameters (`GPS_TYPE` became `GPS1_TYPE`, and so on). 4.7 renamed the telemetry rates (`SRn_*` became `MAVn_*`), the system IDs (`SYSID_THISMAV` became `MAV_SYSID`), and others, and replaced `ARMING_CHECK` with `ARMING_SKIPCHK`. A board upgraded in place converts them, but a saved `.param` file loaded onto a newer release silently skips the old names. `defaults.parm` uses none of them.
