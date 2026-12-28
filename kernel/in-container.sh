#!/bin/bash
# Runs inside the build container; started by build.sh.
# /kernelsrc is a docker volume. Our config and patches arrive in /kernelsrc/input.
set -euo pipefail
TAG=$1 SUFFIX=$2
STABLE=https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git

git config --global --add safe.directory '*'
git config --global advice.detachedHead false
git config --global user.name  "kernel builder"
git config --global user.email "builder@localhost"

echo "== BeagleBoard.org build scripts: $TAG"
cd /kernelsrc
[ -d bb-kernel/.git ] || git init -q bb-kernel
cd bb-kernel
git fetch -q --depth 1 https://github.com/RobertCNelson/bb-kernel "refs/tags/$TAG:refs/tags/$TAG"
git checkout -q -f "$TAG"
git clean -qfd -e KERNEL -e deploy
rm -rf deploy

# shellcheck disable=SC1091
kernel=v$(. ./version.sh >/dev/null; echo "$KERNEL_TAG")
echo "== Linux source: $kernel"
if [ ! -d ../linux-stable/.git ]; then
  rm -rf ../linux-stable
  git clone -q --depth 1 --branch "$kernel" "$STABLE" ../linux-stable.part
  git -C ../linux-stable.part branch -f master        # the build scripts expect one
  mv ../linux-stable.part ../linux-stable
fi
git -C ../linux-stable rev-parse -q --verify "refs/tags/$kernel" >/dev/null ||
  git -C ../linux-stable fetch -q --depth 1 origin "refs/tags/$kernel:refs/tags/$kernel"

cat > system.sh <<EOS
ARCH=\$(uname -m)
CC=arm-linux-gnueabihf-
CORES=$(nproc)
AUTO_BUILD=1
LINUX_GIT=/kernelsrc/linux-stable
EOS

echo "== Local changes"
sed -i "s/^BUILD=.*/&$SUFFIX/" version.sh
cat ../input/*.config >> patches/defconfig
rm -rf patches/local; mkdir patches/local
cp ../input/*.patch patches/local/
cat >> patch.sh <<'EOS'

for p in "${DIR}"/patches/local/*.patch; do
	echo "local patch: $(basename "$p")"
	git -C "${DIR}/KERNEL" am "$p"
done
EOS

ccache -z >/dev/null
SHARED_GIT=1 ./build_deb.sh
ccache -s | head -4

echo "== Checking the result"
config=KERNEL/.config
while read -r line; do
  case $line in CONFIG_*) grep -qx "$line" $config || { echo "MISSING from the built config: $line"; exit 1; };; esac
done < <(cat ../input/*.config)
rm -f deploy/linux-image-*-dbg_*.deb deploy/linux-libc-dev_*.deb
cp $config "deploy/config-$(cat kernel_version)"
ls deploy/linux-image-*.deb
echo "== Built $(cat kernel_version)"
