ARG IMAGE_PLATFORM=linux/386
ARG FINAL_PLATFORM=linux/amd64
FROM --platform=$IMAGE_PLATFORM debian:bookworm-slim AS llvm-mingw
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake ninja-build python3 git ca-certificates curl lld
RUN mkdir /build && curl -fsSL https://codeload.github.com/mstorsjo/llvm-mingw/tar.gz/refs/tags/20261117 \
 | tar -xz -C /build --strip-components=1
WORKDIR /build
ENV TOOLCHAIN_ARCHS=i686 \
    LLVM_CMAKEFLAGS="-DLLVM_TARGETS_TO_BUILD=X86 -DLLVM_PARALLEL_LINK_JOBS=1"
RUN ./build-llvm.sh /opt/llvm-mingw --disable-lldb --disable-clang-tools-extra
RUN ./strip-llvm.sh /opt/llvm-mingw \
 && ./install-wrappers.sh /opt/llvm-mingw \
 && ./build-mingw-w64.sh /opt/llvm-mingw --with-default-msvcrt=ucrt \
 && ./build-compiler-rt.sh /opt/llvm-mingw

FROM --platform=$IMAGE_PLATFORM debian:bookworm-slim AS wine
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential bison flex pkg-config ca-certificates curl
COPY --from=llvm-mingw /opt/llvm-mingw /opt/llvm-mingw
ENV PATH=/opt/llvm-mingw/bin:$PATH
RUN mkdir /src && curl -fsSL https://codeload.github.com/wine-mirror/wine/tar.gz/refs/tags/wine-11.20 \
 | tar -xz -C /src --strip-components=1
WORKDIR /build
RUN CFLAGS=-O2 CROSSCFLAGS=-O2 PKG_CONFIG_LIBDIR=/nonexistent /src/configure \
    --prefix=/opt/w/dist --with-mingw=llvm-mingw --enable-silent-rules \
    --disable-tests --disable-winebus.sys \
    --without-x --without-wayland --without-opengl --without-vulkan \
    --without-alsa --without-coreaudio --without-oss --without-pulse \
    --without-capi --without-cups --without-dbus --without-ffmpeg \
    --without-fontconfig --without-freetype --without-gettext --without-gettextpo \
    --without-gphoto --without-gnutls --without-gssapi --without-gstreamer \
    --without-hwloc --without-krb5 --without-netapi --without-opencl \
    --without-pcap --without-pcsclite --without-sane --without-sdl \
    --without-udev --without-usb --without-v4l2 --without-va
RUN make -j"$(nproc)"
RUN make install-lib \
 && find /opt/w/dist -type f \( -name '*.dll' -o -name '*.exe' -o -name '*.so' -o -name '*.sys' -o -name '*.drv' \
      -o -name '*.ocx' -o -name '*.acm' -o -name '*.cpl' -o -name '*.ax' -o -name '*.tlb' -o -name '*.vxd' \) \
      -exec llvm-strip --strip-unneeded {} +

FROM --platform=$FINAL_PLATFORM debian:bookworm-slim
# 32-bit wine/emu2 only link libc+libm, so libc6:i386 is the only multilib needed. git for CI checkouts.
RUN dpkg --add-architecture i386 && apt-get update \
 && apt-get install -y --no-install-recommends libc6:i386 git ca-certificates && rm -rf /var/lib/apt/lists/*
ENV WINEARCH=win32 \
    WINEPREFIX=/opt/w/prefix \
    WINEDEBUG=-all \
    WINEDLLOVERRIDES="mscoree,mshtml=" \
    XDG_RUNTIME_DIR=/tmp/xdg \
    PATH=/opt/w/dist/bin:$PATH \
    LANG=C.UTF-8
RUN --mount=type=bind,from=wine,source=/opt/w/dist,target=/mnt/dist \
    set -e; mkdir -m 700 $XDG_RUNTIME_DIR; mkdir -p /opt/w && cp -a /mnt/dist /opt/w/dist \
 && wineboot --init && wineserver --wait \
 && cd /opt/w/prefix/drive_c/windows \
 && for f in system32/*.dll system32/*.exe; do \
      s=/opt/w/dist/lib/wine/i386-windows/$(basename $f); \
      if [ -f "$s" ] && cmp -s "$f" "$s"; then ln -f "$s" "$f"; fi; done
COPY --chmod=755 versions /usr/local/bin/versions
WORKDIR /work
ENTRYPOINT ["wine"]
