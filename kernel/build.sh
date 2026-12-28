#!/bin/bash
# Build a BeagleBone Black kernel package on a Mac (Colima) or on Linux.
#
#   ./build.sh [TAG]    build, e.g. ./build.sh 6.18.70-bone69
#   ./build.sh tags     list recent 6.18 tags
#   ./build.sh wait     pick up a running build again (after Ctrl-C)
#   ./build.sh shell    open a shell in the build container
#   ./build.sh clean    delete the build volume (sources and compiler cache)
#
# SUFFIX=-mine ./build.sh ... changes the end of the kernel name (default -bw1).
set -euo pipefail
cd "$(dirname "$0")"
DEFAULT_TAG=6.18.70-bone69
SUFFIX=${SUFFIX:--bw1}
IMAGE=beaglewire-kernel VOLUME=beaglewire-kernel NAME=beaglewire-kernel-build

die() { echo "$*" >&2; exit 1; }
case "${1:-}" in
  -h|--help) sed -n '2,/^set/p' "$0" | sed '$d;s/^# \{0,1\}//'; exit ;;
  tags) git ls-remote --tags https://github.com/RobertCNelson/bb-kernel '6.18.*' |
          sed 's#.*/##' | grep -v '\^' | sort -t. -k3 -n | tail -8; exit ;;
esac
docker info >/dev/null 2>&1 || die "Docker is not running. On a Mac: colima start --cpu 8 --memory 16 --disk 60"

finish() {   # follow the running build, then copy the result out
  mkdir -p out
  echo "Building in the background; Ctrl-C stops watching, not the build."
  docker logs -f "$NAME" 2>&1 | tee out/build.log | grep --line-buffered -E '^(== |MISSING)|[Ee]rror:|local patch:' || true
  rc=$(docker wait "$NAME")
  if [ "$rc" != 0 ]; then tail -25 out/build.log; die "Build failed; full log in kernel/out/build.log"; fi
  docker run --rm -v "$VOLUME:/kernelsrc" "$IMAGE" tar -C /kernelsrc/bb-kernel/deploy -cf - . | tar -C out -xf -
  docker rm "$NAME" >/dev/null
  ls -lh out/*.deb
}
running() { [ -n "$(docker ps -q -f "name=^$NAME\$")" ]; }

case "${1:-build}" in
  wait)  docker inspect "$NAME" >/dev/null 2>&1 || die "No build to wait for."; finish ;;
  shell) docker run --rm -it -v "$VOLUME:/kernelsrc" "$IMAGE" bash ;;
  clean) running && die "A build is running."; docker rm "$NAME" >/dev/null 2>&1 || true
         docker volume rm "$VOLUME" ;;
  *)
    running && die "A build is already running; use ./build.sh wait"
    tag=${1:-$DEFAULT_TAG}; [ "$tag" = build ] && tag=$DEFAULT_TAG
    docker rm "$NAME" >/dev/null 2>&1 || true
    docker build -q -t "$IMAGE" . >/dev/null
    # Copy inputs through a pipe, so no folder sharing with the VM is needed.
    stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
    cp ./*.config "$stage/"; cp ../dkms/fpga-mgr-firmware.patch "$stage/0000-fpga-mgr-firmware.patch"
    for p in patches/*.patch; do [ -e "$p" ] && cp "$p" "$stage/"; done
    COPYFILE_DISABLE=1 tar -C "$stage" -cf - . | docker run --rm -i -v "$VOLUME:/kernelsrc" "$IMAGE" \
      bash -c 'rm -rf /kernelsrc/input && mkdir /kernelsrc/input && tar --warning=no-unknown-keyword --no-same-owner -C /kernelsrc/input -xf -'
    docker run -d --name "$NAME" -v "$VOLUME:/kernelsrc" "$IMAGE" build-in-container "$tag" "$SUFFIX" >/dev/null
    finish ;;
esac
