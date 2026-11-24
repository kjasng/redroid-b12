ARG BASE_IMAGE=redroid/redroid:12.0.0-latest@sha256:52332b2d74f337982d5ac281a8020ec297fb1ea05cbdcdaaa9c19a2065ae1adc
FROM ${BASE_IMAGE}
LABEL org.opencontainers.image.title="B-12 Android 12 test profile" \
      org.opencontainers.image.description="Redroid AMD64 with OPPO PFTM20 identity and 1080x1920 display; not OPPO firmware"
# Keep Redroid hardware/HAL and ABI properties: changing them can prevent boot.
# These identity overrides are supported by Redroid init, not Android setprop.
ENTRYPOINT ["/init", "qemu=1", "androidboot.hardware=redroid", "ro.product.brand=OPPO", "ro.product.manufacturer=OPPO", "ro.product.model=PFTM20", "ro.product.name=PFTM20", "ro.product.device=OP526D", "ro.build.fingerprint=OPPO/PFTM20/OP526D:12/SP1A.210812.016/S.202211152236:user/release-keys"]
CMD ["androidboot.use_memfd=1", "androidboot.redroid_width=1080", "androidboot.redroid_height=1920", "androidboot.redroid_dpi=480", "androidboot.redroid_fps=30", "androidboot.redroid_gpu_mode=guest"]
