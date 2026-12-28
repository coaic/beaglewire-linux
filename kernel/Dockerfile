FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
    gcc-arm-linux-gnueabihf \
    g++-arm-linux-gnueabihf \
    build-essential \
    make \
    bc \
    bison \
    flex \
    libssl-dev \
    libelf-dev \
    libncurses-dev \
    libmpc-dev \
    libdw-dev \
    lsb-release \
    lz4 \
    man-db \
    gettext \
    pkg-config \
    xz-utils \
    zstd \
    git \
    wget \
    cpio \
    python3 \
    rsync \
    file \
    lzop \
    u-boot-tools \
    device-tree-compiler \
    dpkg-dev \
    fakeroot \
    kmod \
    pahole \
    rustc \
    rustfmt \
    rust-clippy \
    rust-src \
    bindgen \
    ca-certificates \
    ccache \
    debhelper \
  && rm -rf /var/lib/apt/lists/*

ENV ARCH=arm
ENV CROSS_COMPILE=arm-linux-gnueabihf-
# On the build volume, so it survives the container
ENV CCACHE_DIR=/kernelsrc/.ccache
ENV CCACHE_MAXSIZE=15G
# The packaging step calls the compiler directly, so put ccache in front of it
ENV PATH=/usr/lib/ccache:$PATH

COPY in-container.sh /usr/local/bin/build-in-container
WORKDIR /kernelsrc
