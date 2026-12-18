#!/bin/bash
# Installation of EchoPilot AI hwdef files for Ardupilot
# Usage: ./install_ardupilot.sh [path to ardupilot]
#
# Supports ArduPilot 4.5.x, 4.6.x and 4.7.x. A few hwdef lines changed names
# in 4.7, so the matching hwdef.dat is chosen from the ArduPilot version.

if [[ $# != 1 ]] ; then
  echo 'USAGE: ./install_ardupilot.sh <Path to ardupilot e.g. ~/ardupilot>'
  exit 0
fi

if [ ! -d $1 ]
then
    echo "Error: Path to ardupilot does not appear to be valid, please fix and try again."
    exit 1
fi

INSTALL_PATH=$(realpath -s $1)
echo "Using Install Path: " $INSTALL_PATH

# find the ArduPilot release (every vehicle in a tree carries the same major.minor)
VERSION_H=$INSTALL_PATH/ArduCopter/version.h
if [ ! -f "$VERSION_H" ]; then
    echo "Error: $VERSION_H not found; is this an ArduPilot source tree?"
    exit 1
fi
MAJOR=$(sed -n 's/^#define FW_MAJOR *\([0-9]*\).*/\1/p' "$VERSION_H")
MINOR=$(sed -n 's/^#define FW_MINOR *\([0-9]*\).*/\1/p' "$VERSION_H")
if [ -z "$MAJOR" ] || [ -z "$MINOR" ]; then
    echo "Error: could not read the ArduPilot version from $VERSION_H"
    exit 1
fi
echo "ArduPilot version: $MAJOR.$MINOR"

if [ "$MAJOR" -gt 4 ] || { [ "$MAJOR" -eq 4 ] && [ "$MINOR" -ge 7 ]; }; then
    HWDEF_VARIANT=hwdef.dat
elif [ "$MAJOR" -eq 4 ] && [ "$MINOR" -ge 5 ]; then
    HWDEF_VARIANT=hwdef-4.5-4.6.dat
else
    echo "Error: ArduPilot $MAJOR.$MINOR is older than 4.5, which these files have not been tested with."
    exit 1
fi

echo "Copying hwdef files..."

# copy files
DEST=$INSTALL_PATH/libraries/AP_HAL_ChibiOS/hwdef/EchoPilotAI
rm -rf $DEST
cp ardupilot/libraries/AP_HAL_ChibiOS/hwdef/EchoPilotAI -r $DEST
if [ "$HWDEF_VARIANT" != hwdef.dat ]; then
    cp $DEST/$HWDEF_VARIANT $DEST/hwdef.dat
fi
rm -f $DEST/hwdef-4.5-4.6.dat
echo "Using $HWDEF_VARIANT as hwdef.dat"
cp ardupilot/Tools/bootloaders/EchoPilotAI_bl.bin $INSTALL_PATH/Tools/bootloaders/.

echo "Complete."
echo "You may now build ardupilot (e.g. copter) using:"
echo "cd" $INSTALL_PATH
echo "./waf configure --board EchoPilotAI"
echo "./waf copter"
