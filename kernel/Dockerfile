FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential flex bison dwarves libssl-dev libelf-dev cpio \
    qemu-utils rsync ca-certificates curl xz-utils bc kmod e2fsprogs python3 \
    && rm -rf /var/lib/apt/lists/*
COPY build.sh /usr/local/bin/build-redroid-kernel
RUN sed -i 's/\r$//' /usr/local/bin/build-redroid-kernel && chmod +x /usr/local/bin/build-redroid-kernel
ENTRYPOINT ["/usr/local/bin/build-redroid-kernel"]
