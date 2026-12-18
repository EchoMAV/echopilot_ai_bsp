#!/bin/bash
# Build EchoPilot AI ArduPilot firmware in a Docker container.
#
#   ./build_ardupilot_docker.sh list                    show available builds
#   ./build_ardupilot_docker.sh plane-4.6.3 copter-4.7.3 build one or more
#   ./build_ardupilot_docker.sh all                     build every release below
#
# Needs only git and Docker on the host: any recent Linux works, not just
# Ubuntu 22.04. The toolchain runs in ArduPilot's own Dockerfile, built on
# Ubuntu 22.04 (Python 3.10), which every release below compiles with.
# ArduSub 4.5.7 does not build on Ubuntu 24.04 (Python 3.12).
#
# Each release is fetched from GitHub at a pinned commit into $WORK, the
# EchoPilot AI files are installed with install_ardupilot.sh, and the .apj
# goes to $OUT. Re-runs reuse the fetched sources and compile incrementally.
set -euo pipefail

BSP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${WORK:-$BSP/build-work}" OUT="${OUT:-$BSP/firmware}"
IMAGE="${IMAGE:-ardupilot-jammy}"
UPSTREAM=https://github.com/ArduPilot/ardupilot
BOARD=EchoPilotAI

# id, upstream tag, pinned commit, waf target
RELEASES="
copter-4.7.3 Copter-4.7.3  d9c5097c3d8333435712ffed86bca8ce00c4bb46 copter
plane-4.7.3  Plane-4.7.3   d9c5097c3d8333435712ffed86bca8ce00c4bb46 plane
rover-4.7.3  Rover-4.7.3   d9c5097c3d8333435712ffed86bca8ce00c4bb46 rover
sub-4.7.3    Sub-4.7.3     d9c5097c3d8333435712ffed86bca8ce00c4bb46 sub
copter-4.6.3 Copter-4.6.3  92b0cd788ec29406f26c6f9c31d5ceedbd1cc538 copter
plane-4.6.3  Plane-4.6.3   3fc7011a7d3dc047cbb17d8bd98ee94577d144c6 plane
rover-4.6.3  Rover-4.6.3   3fc7011a7d3dc047cbb17d8bd98ee94577d144c6 rover
plane-4.6.2  Plane-4.6.2   1ebd4d996e8b6bbeb1462a9655c00aa861d5beef plane
copter-4.5.7 Copter-4.5.7  2a3dc4b7bf2507120f7378a7b2fde73185e0c325 copter
plane-4.5.7  Plane-4.5.7   0358a9c210bc6c965006f5d6029239b7033616df plane
rover-4.5.7  Rover-4.5.7   52bed8d542003c4767fea21b0f5a78fe864a377f rover
sub-4.5.7    ArduSub-4.5.7 30257f01185471ab4c1ac544e47d1b4437e44c98 sub
"

die() { echo "Error: $*" >&2; exit 1; }
rows() { echo "$RELEASES" | grep -v '^$'; }

if [ $# -eq 0 ] || [ "$1" = list ]; then
  rows | awk '{printf "%-14s %s\n", $1, $2}'; exit 0
fi
IDS=()
for arg in "$@"; do
  if [ "$arg" = all ]; then
    mapfile -t -O "${#IDS[@]}" IDS < <(rows | cut -d' ' -f1)
  else
    rows | cut -d' ' -f1 | grep -qxF -- "$arg" || die "unknown build '$arg' (try: $0 list)"
    IDS+=("$arg")
  fi
done
command -v docker >/dev/null || die "docker is not installed"
BOARD_ID="$(sed -n 's/^APJ_BOARD_ID *\([0-9]*\).*/\1/p' "$BSP/ardupilot/libraries/AP_HAL_ChibiOS/hwdef/$BOARD/hwdef-common.dat")"
mkdir -p "$WORK" "$OUT" "$WORK/logs"

get_tree() { # <tree> <tag> <commit>
  if [ ! -d "$1/.git" ]; then
    git init -q "$1"; git -C "$1" remote add origin "$UPSTREAM"
  fi
  if [ "$(git -C "$1" rev-parse -q --verify HEAD || true)" != "$3" ]; then
    git -C "$1" fetch -q --depth 1 origin "refs/tags/$2"
    git -C "$1" checkout -q -f --detach FETCH_HEAD
  fi
  [ "$(git -C "$1" rev-parse HEAD)" = "$3" ] || { echo "tag $2 is not at the pinned commit $3"; return 1; }
  git -C "$1" submodule update -q --init --recursive --force --depth 1
}

in_container() { # <tree> <command>
  docker run --rm --network none -v "$1:/ardupilot" -u "$(id -u):$(id -g)" "$IMAGE" bash -c "$2" </dev/null
}

build_image() {
  set -euo pipefail
  local ctx="$WORK/image-context"
  get_tree "$ctx" Copter-4.7.3 d9c5097c3d8333435712ffed86bca8ce00c4bb46
  # shellcheck disable=SC2086
  docker build "$ctx" -t "$IMAGE" --progress=plain --build-arg TAG=22.04 \
    --build-arg USER_UID="$(id -u)" --build-arg USER_GID="$(id -g)" ${DOCKER_BUILD_ARGS:-}
}

build_one() { # <id>
  set -euo pipefail
  local tag commit target tree
  read -r _ tag commit target < <(rows | awk -v id="$1" '$1 == id')
  tree="$WORK/ardupilot-${tag#*-}"; [ "$tag" = "ArduSub-4.5.7" ] && tree="$tree-sub"
  get_tree "$tree" "$tag" "$commit"
  (cd "$BSP" && ./install_ardupilot.sh "$tree")
  in_container "$tree" "./waf configure --board $BOARD && ./waf $target"
  cp "$tree/build/$BOARD/bin/ardu$target.apj" "$OUT/$1.apj"
  python3 - "$OUT/$1.apj" "$commit" "$BOARD_ID" <<'PY'
import json, sys
apj, commit, board = json.load(open(sys.argv[1])), sys.argv[2], int(sys.argv[3])
if apj["board_id"] != board:
    sys.exit(f"board ID {apj['board_id']} in the .apj is not {board}")
if not commit.startswith(apj["git_identity"]):
    sys.exit("source commit in the .apj does not match the pinned commit")
PY
}

# run <log name> <function> [args]: sets RC. Never call this from if, && or ||:
# bash then ignores errexit inside the function and failures go unnoticed.
run() {
  local log="$WORK/logs/$1.log"; shift
  set +e; ( set -e; "$@" ) > "$log" 2>&1; RC=$?; set -e
}

if [ -z "$(docker images -q "$IMAGE")" ]; then
  echo "Building container image $IMAGE (one time, can take 15+ minutes)"
  run image build_image
  [ "$RC" = 0 ] || die "image build failed, see $WORK/logs/image.log"
fi

failed=0
for id in "${IDS[@]}"; do
  start=$SECONDS; rm -f "$OUT/$id.apj"
  run "$id" build_one "$id"
  if [ "$RC" = 0 ]; then
    printf '%-14s OK    %3ds  %s\n' "$id" $((SECONDS - start)) "$OUT/$id.apj"
  else
    rm -f "$OUT/$id.apj"; failed=$((failed + 1))
    printf '%-14s FAIL  %3ds  see %s\n' "$id" $((SECONDS - start)) "$WORK/logs/$id.log"
  fi
done
[ "$failed" = 0 ] || die "$failed build(s) failed"
