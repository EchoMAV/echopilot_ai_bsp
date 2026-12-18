# EchoPilot AI Board Support Package

This repo provides the board support files for the EchoPilot AI hardware.  

Clone this repo:  
```
git clone https://github.com/EchoMAV/echopilot_ai_bsp
cd echopilot_ai_bsp
```
Checkout the appropriate branch for your EchoPilot AI board revision (Revision is noted near the FAN connector). E.g., for revision 0:  
```
git checkout board_revision_0
```
Now proceed using the install scripts below based on what firmware you are building.

## ArduPilot

Supported releases: ArduPilot 4.5.x, 4.6.x and 4.7.x (tested on hardware with 4.5.7, 4.6.2, 4.6.3 and 4.7.3; see [ardupilot/NOTES.md](ardupilot/NOTES.md)).

A few hwdef lines changed names in ArduPilot 4.7, so the board definition is split into `hwdef-common.dat` plus two short files: `hwdef.dat` for 4.7 and later and `hwdef-4.5-4.6.dat` for 4.5 and 4.6. The install script reads the ArduPilot version and installs the right one as `hwdef.dat`.

Assuming that ArduPilot is installed at `~/ardupilot`.    

To install the hwdef files for ArduPilot (assuming ArduPilot code base is already set up and you can successfully compile), then:
```
./install_ardupilot.sh ~/ardupilot
```

### Building with Docker

`build_ardupilot_docker.sh` builds firmware without setting up a native build environment. It needs only git and Docker, on any recent Linux distribution (tested on Pop!_OS 24.04). It fetches each ArduPilot release at a pinned commit, installs these files with `install_ardupilot.sh`, and compiles inside ArduPilot's own Docker image built on Ubuntu 22.04.

```
./build_ardupilot_docker.sh list                       # available builds
./build_ardupilot_docker.sh plane-4.6.3 copter-4.7.3   # one or more
./build_ardupilot_docker.sh all                        # every release in the list
```

Firmware goes to `firmware/<vehicle>-<version>.apj`; sources and logs go to `build-work/` (about 7 GB for every release). The first run builds the image, which takes 15 minutes or more. After that a build takes under 2 minutes, or seconds when nothing changed.

The image uses Ubuntu 22.04 because ArduSub 4.5.7 needs Python 3.10 or older (its build tool uses a module that Python 3.12 removed). The 4.5.7, 4.6.3 and 4.7.3 releases of the other vehicles also build on Ubuntu 24.04.

### Checking a board after flashing

`tools/check_params.py` reads a parameter list saved from Mission Planner (CONFIG > Full Parameter List > Save) and reports the vehicle and release, whether each onboard sensor was detected on the expected bus, and whether the board's default parameters were applied. Save the list after "Reset to Default" and a reboot, so the sensor IDs come from the new firmware.

```
python3 tools/check_params.py plane-4.6.3.param
```

## PX4

Assuming that PX4 is installed at `~/PX4-Autopilot`. If not, please adjust the path argument to the script below.  

To install the board files for PX4 (assuming PX4 code base is already set up and you can succesfully build PX4):
```
./install_px4.sh ~/PX4-Autopilot
```

## Linux for Tegra Xavier NX

Assuming that L4T (Linux_for_Tegra) folder is installed at `~/XavierNX/Linux_for_Tegra`. If not, please adjust the path argument for the script below.  

Select the appropriate install script for the Jetson hardware used. e.g. XavierNX = `install_l4t_xavier_nx.sh`.  

To install the BSP files to build L4T:
```
./install_l4t_xavier_nx.sh ~/XavierNX/Linux_for_Tegra
```

## Linux for Tegra Nano

Assuming that L4T (Linux_for_Tegra) folder is installed at `~/Nano/Linux_for_Tegra`. If not, please adjust the path argument for the script below.  

Select the appropriate install script for the Jetson hardware used. e.g. Nano = `install_l4t_nano.sh`.  

To install the BSP files to build L4T:
```
./install_l4t_nano.sh ~/Nano/Linux_for_Tegra
```