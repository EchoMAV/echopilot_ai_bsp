# EchoPilot AI PX4 notes

Work by Sparx Engineering, December 2026. AI-assisted (Claude, from Anthropic); every change and hardware test was reviewed and run by a Sparx engineer.

## What changed in this branch

The PX4 board files were last updated for PX4 1.15. These changes make them build and run on PX4 v1.17.0 and v1.18.0.

| Change | Why |
|---|---|
| `default.px4board`: `MODULES_FW_POS_CONTROL_L1` replaced by `MODULES_FW_LATERAL_LONGITUDINAL_CONTROL` and `MODULES_FW_MODE_MANAGER` | The old module no longer exists (it was already renamed in 1.15), so current builds have no fixed-wing position control: no position, altitude or auto modes for planes, and no VTOL forward flight. With the new names it is built in; confirmed on hardware with 1.17.0 and 1.18.0. |
| `default.px4board`: `MODULES_ROVER_POS_CONTROL` and `MODULES_MICRODDS_CLIENT` removed | Neither exists any more. `MICRODDS_CLIENT` is the old name for `MODULES_UXRCE_DDS_CLIENT`, which the file already sets. Rover support in current PX4 is split into `MODULES_ROVER_ACKERMANN`, `_DIFFERENTIAL` and `_MECANUM`; none were added (see questions). |
| `default.px4board`: `MODULES_SIMULATION_SIMULATOR_SIH`, `SYSTEMCMDS_SD_BENCH` and `SYSTEMCMDS_SD_STRESS` removed; `COMMON_BAROMETERS` replaced by `DRIVERS_BAROMETER_MS5611` | With fixed-wing position control restored, 1.17.0 was 40.5 KB over the 1920 KB flash limit. These are the on-board simulator (22.6 KB), two SD card test tools (3.7 KB) and every barometer driver except the board's own MS5611 (36 KB). **External barometers are no longer supported.** |
| `board_config.h`: `HEATER_NUM`, `GPIO_HEATER1_OUTPUT` and `HEATER1_OUTPUT_EN` added | PX4 1.18's heater driver supports several heaters and requires numbered names; 1.18 does not compile without them. They point at the existing heater pin. Unused by 1.17. |
| `nsh/defconfig`: `CONFIG_PTHREAD_MUTEX_TYPES=y` added | PX4 1.18's MAVLink needs recursive mutexes. Without this it does not compile; with a stale NuttX build it compiles but MAVLink deadlocks at start-up, so the board never connects to a ground station. 91 of 111 upstream boards set it in 1.18. |
| `install_px4.sh` | Exits with an error code when the path is wrong, and removes an earlier copy of the board files before copying. |
| `build_px4_docker.sh` added | Builds each listed release in PX4's own build image. Always builds clean (see below). |
| `tools/check_px4_params.py` added | Checks a saved parameter file and the `sensors status` output for the onboard sensors and board defaults. |

Everything else in the board files is unchanged, including `rc.board_defaults` and the bootloader.

Flash use: 1.17.0 1,923,384 bytes (97.8%); 1.18.0 1,949,380 bytes (99.1%, 16.6 KB free). There is little room left for new features in later releases.

**Always build PX4 clean after changing `nuttx-config`.** PX4 compiles NuttX inside the source tree (`platforms/nuttx/NuttX`), not in `build/`, and a changed defconfig does not recompile those objects. Deleting `build/` is not enough. `build_px4_docker.sh` runs `git clean` on the NuttX and apps trees before every build.

## Hardware tests

Tested on one revision 1B board with QGroundControl: flash, reset all parameters to default, reboot, tilt and rotate the board, then save the parameter file and the `sensors status` output and run `tools/check_px4_params.py`.

| | 1.17.0 | 1.18.0 |
|---|---|---|
| Connects to QGroundControl, `ver all` shows the release | Pass | Pass |
| 3 × ICM42688P IMUs detected, readings sensible | Pass | Pass |
| 2 × MS5611 barometers detected, readings sensible | Pass | Pass |
| RM3100 compass | not detected | not detected (self test fails on X and Y) |
| Fixed-wing position control built in | Pass | Pass |
| Board defaults (thermal control, TELEM2 at 500 kbaud, battery channels) | Pass | Pass |

The test board's compass is also faulty under ArduPilot, most likely because the board went through HALT testing; it needs checking on another board.

Not yet tested: PWM output signals, battery inputs, CAN peripherals and external I2C devices.

Both results come from the `.px4` files that `build_px4_docker.sh` built from this branch, starting from a fresh clone.

## Questions for EchoMAV

These are left as they were; each needs your call.

1. **Board ID 1404** is also used upstream by ArduPilot's `AP_HW_VIMDRONES_FLOW` (see `ardupilot/NOTES.md`). PX4 has no entry for the EchoPilot AI.
2. **External sensors:** to fit 1.17 and 1.18 in flash, only the MS5611 barometer driver is kept. Optical flow (20.3 KB) and telemetry (14.1 KB) driver bundles are still built in; dropping one of them instead would bring the other barometer drivers back.
3. **Rover:** the old rover module was removed. Add `MODULES_ROVER_ACKERMANN`, `_DIFFERENTIAL` or `_MECANUM` if rovers are needed, flash space permitting.
4. **`rc.board_defaults`:** `SYS_USE_IO` does not exist in 1.17 or 1.18 (the boot log reports "Parameter SYS_USE_IO not found"). `BAT1_I_CHANNEL` and `BAT2_I_CHANNEL` no longer exist in 1.18; the current channels now come from `board_config.h`, which already gives 17 and 15, so nothing changes. The lines are harmless.
