#!/bin/bash
# Build the Debian package. Runs in a debian:trixie container, with the
# repository at /src (read only) and the result going to /out.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get install -y -q --no-install-recommends build-essential debhelper dh-dkms \
  device-tree-compiler cpp lintian python3
mkdir /build
cp -R /src /build/src
cd /build/src
rm -rf out
dpkg-buildpackage -us -uc -b
lintian --allow-root --fail-on error ../*.deb
dpkg -c ../*.deb
cp ../*.deb /out/
