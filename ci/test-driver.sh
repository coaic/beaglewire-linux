#!/bin/bash
# Install the package as a user would, then have DKMS build the driver for a
# stock BeagleBoard.org kernel. Runs in an armhf debian:trixie container, with
# the repository at /src and the package in /src/out.
#   test-driver.sh "newest 6.18"    newest release of one series
#   test-driver.sh newest           newest release of any series
set -euo pipefail
series=${1#newest}; series=${series# }
export DEBIAN_FRONTEND=noninteractive

apt-get update -q
apt-get install -y -q --no-install-recommends ca-certificates
install -m 644 /src/ci/rcn-ee-2025-archive-keyring.gpg /usr/share/keyrings/
echo "deb [arch=armhf signed-by=/usr/share/keyrings/rcn-ee-2025-archive-keyring.gpg] https://debian.beagleboard.org/debian-trixie-armhf/ trixie main" \
  > /etc/apt/sources.list.d/beagleboard.list
apt-get update -q

# Releases only, not -rc kernels.
kernel=$(apt-cache pkgnames linux-headers- | sed -n 's/^linux-headers-//p' |
  grep -E "^${series//./\\.}[0-9.]*-bone[0-9]+\$" | sort -V | tail -1)
[ -n "$kernel" ] || { echo "no kernel headers found for '$1'"; exit 1; }
echo "== Kernel $kernel"

apt-get install -y -q --no-install-recommends build-essential kmod "linux-headers-$kernel" /src/out/*.deb
version=$(dpkg-query -W -f '${Version}' beaglewire)
status=$(dkms status -m beaglewire -v "$version" -k "$kernel")
[[ $status == *installed* ]] ||
  dkms install -m beaglewire -v "$version" -k "$kernel" ||
  { cat "/var/lib/dkms/beaglewire/$version/build/make.log" || true; exit 1; }

log=$(find /var/lib/dkms/beaglewire -name make.log | head -1)
if grep -i 'warning:' "$log"; then echo "The driver compiles with warnings"; exit 1; fi
# Look at the files themselves: only the headers are installed here, not the
# kernel, so the module index is incomplete.
for m in fpga-mgr ice40-spi; do
  file=$(find "/lib/modules/$kernel/updates/dkms" -name "$m.ko*")
  [ -n "$file" ] || { echo "$m was not installed"; exit 1; }
  [[ $(modinfo -F vermagic "$file") == "$kernel "* ]] || { echo "$m is for another kernel"; exit 1; }
done
echo "== OK: beaglewire $version builds for $kernel"
