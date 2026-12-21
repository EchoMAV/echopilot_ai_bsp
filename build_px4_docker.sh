#!/bin/bash
# Build EchoPilot AI PX4 firmware in a Docker container.
#
#   ./build_px4_docker.sh list               show available builds
#   ./build_px4_docker.sh px4-1.18.0         build one or more
#   ./build_px4_docker.sh all                build every release below
#
# Needs only git and Docker on the host. Each release compiles in the PX4
# build image that the release's own Tools/docker_run.sh names.
#
# Each release is fetched from GitHub at a pinned commit into $WORK, the
# EchoPilot AI files are installed with install_px4.sh, and the .px4 goes to
# $OUT. Every build starts clean: PX4 compiles NuttX inside the source tree,
# and an incremental build can keep NuttX objects compiled under an older
# board config.
set -euo pipefail

BSP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK="${WORK:-$BSP/build-work}" OUT="${OUT:-$BSP/firmware}"
UPSTREAM=https://github.com/PX4/PX4-Autopilot
TARGET=echomav_echopilot-ai_default

# id, upstream tag, pinned commit, build image
RELEASES="
px4-1.18.0 v1.18.0 935addf1d6bec6e955b155494a52e7eb4b750eb3 px4io/px4-dev:v1.17.0-beta1
px4-1.17.0 v1.17.0 d6f12ad1c4f70ad3230afd7d86e971421e02fef4 px4io/px4-dev:v1.16.0-rc1-258-g0369abd556
"

die() { echo "Error: $*" >&2; exit 1; }
rows() { echo "$RELEASES" | grep -v '^$'; }

if [ $# -eq 0 ] || [ "$1" = list ]; then
  rows | awk '{printf "%-12s %s\n", $1, $2}'; exit 0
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
BOARD_ID="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["board_id"])' \
  "$BSP/PX4-Autopilot/boards/echomav/echopilot-ai/firmware.prototype")"
mkdir -p "$WORK" "$OUT" "$WORK/logs"

get_tree() { # <tree> <tag> <commit>
  if [ ! -d "$1/.git" ]; then
    git init -q "$1"; git -C "$1" remote add origin "$UPSTREAM"
  fi
  if [ "$(git -C "$1" rev-parse -q --verify HEAD || true)" != "$3" ]; then
    git -C "$1" fetch -q --depth 1 origin "refs/tags/$2:refs/tags/$2"
    git -C "$1" checkout -q -f --detach "$2"
  fi
  [ "$(git -C "$1" rev-parse HEAD)" = "$3" ] || { echo "tag $2 is not at the pinned commit $3"; return 1; }
  git -C "$1" submodule update -q --init --recursive --force --depth 1
}

build_one() { # <id>
  set -euo pipefail
  local tag commit image tree
  read -r _ tag commit image < <(rows | awk -v id="$1" '$1 == id')
  tree="$WORK/PX4-Autopilot-$tag"
  get_tree "$tree" "$tag" "$commit"
  (cd "$BSP" && ./install_px4.sh "$tree")
  rm -rf "$tree/build/$TARGET"
  git -C "$tree/platforms/nuttx/NuttX/nuttx" clean -fdxq
  git -C "$tree/platforms/nuttx/NuttX/apps" clean -fdxq
  docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -e CCACHE_DISABLE=1 \
    -v "$tree:$tree" -w "$tree" "$image" make "$TARGET" </dev/null
  cp "$tree/build/$TARGET/$TARGET.px4" "$OUT/$1.px4"
  python3 - "$OUT/$1.px4" "$commit" "$BOARD_ID" <<'PY'
import json, sys
fw, commit, board = json.load(open(sys.argv[1])), sys.argv[2], int(sys.argv[3])
if fw["board_id"] != board:
    sys.exit(f"board ID {fw['board_id']} in the .px4 is not {board}")
if fw["git_hash"] != commit:
    sys.exit("source commit in the .px4 does not match the pinned commit")
print(f"flash: {fw['image_size']} of {fw['image_maxsize']} bytes "
      f"({100 * fw['image_size'] / fw['image_maxsize']:.1f}%)")
PY
}

# run <log name> <function> [args]: sets RC. Never call this from if, && or ||:
# bash then ignores errexit inside the function and failures go unnoticed.
run() {
  local log="$WORK/logs/$1.log"; shift
  set +e; ( set -e; "$@" ) > "$log" 2>&1; RC=$?; set -e
}

failed=0
for id in "${IDS[@]}"; do
  start=$SECONDS; rm -f "$OUT/$id.px4"
  run "$id" build_one "$id"
  if [ "$RC" = 0 ]; then
    printf '%-12s OK    %4ds  %s  %s\n' "$id" $((SECONDS - start)) "$OUT/$id.px4" \
      "$(grep '^flash: ' "$WORK/logs/$id.log" | tail -1)"
  else
    rm -f "$OUT/$id.px4"; failed=$((failed + 1))
    printf '%-12s FAIL  %4ds  see %s\n' "$id" $((SECONDS - start)) "$WORK/logs/$id.log"
  fi
done
[ "$failed" = 0 ] || die "$failed build(s) failed"
