#!/bin/bash
set -euo pipefail
tag=linux-msft-wsl-6.18.58.1
mkdir -p /work /output
cd /work
if [ ! -d source ]; then
    curl --fail --location --retry 3 "https://github.com/microsoft/WSL2-Linux-Kernel/archive/refs/tags/${tag}.tar.gz" -o source.tar.gz
    mkdir source
    tar -xzf source.tar.gz --strip-components=1 -C source
fi
cd source
cp Microsoft/config-wsl .config
scripts/config --enable ANDROID_BINDER_IPC --enable ANDROID_BINDERFS \
    --set-str ANDROID_BINDER_DEVICES 'binder,hwbinder,vndbinder' \
    --enable DMABUF_HEAPS --enable DMABUF_HEAPS_SYSTEM \
    --enable IPV6 --enable IPV6_ROUTER_PREF --enable IPV6_ROUTE_INFO \
    --enable IPV6_MULTIPLE_TABLES --enable IPV6_SUBTREES \
    --set-str LOCALVERSION '-microsoft-standard-WSL2-redroid' \
    --disable LOCALVERSION_AUTO
make olddefconfig
grep -q '^CONFIG_ANDROID_BINDER_IPC=y$' .config
grep -q '^CONFIG_ANDROID_BINDERFS=y$' .config
grep -q '^CONFIG_DMABUF_HEAPS_SYSTEM=y$' .config
make -j"${JOBS:-16}" bzImage modules
make INSTALL_MOD_PATH=/work/modules INSTALL_MOD_STRIP=1 modules_install
release=$(make -s kernelrelease)
# Current WSL artifact disk layout, per Microsoft's 6.18 build instructions.
mkdir -p "/work/staging/$release"
mkdir -p "/work/staging/$release/modules"
rsync -a --delete "/work/modules/lib/modules/$release/" "/work/staging/$release/modules/"
rm -f "/work/staging/$release/modules/build" "/work/staging/$release/modules/source"
make headers_install INSTALL_HDR_PATH="/work/staging/$release/linux-headers"
mkdir -p "/work/staging/$release/perf"
bytes=$(du -sb /work/staging | awk '{print $1}')
blocks=$(( (bytes + 256 * 1024 * 1024 + 1023) / 1024 ))
inodes=$(( $(find /work/staging | wc -l) + 4096 ))
mke2fs -F -L '' -d /work/staging -N "$inodes" -b 1024 -t ext4 /work/modules.img "$blocks"
qemu-img convert -O vhdx /work/modules.img /output/modules-next.vhdx
mv /output/modules-next.vhdx /output/modules.vhdx
cp arch/x86/boot/bzImage /output/bzImage
cp .config /output/kernel.config
printf '%s\n' "$release" > /output/kernel-release.txt
cd /output
sha256sum bzImage modules.vhdx > SHA256SUMS
echo "Kernel build complete: $release"
