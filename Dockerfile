FROM ubuntu:noble AS builder

ENV DEBIAN_FRONTEND=noninteractive

WORKDIR /workdir

# update system
RUN apt-get update && \
    apt-get -y full-upgrade

# ffmpeg build dependencies
RUN apt-get install -y --no-install-recommends \
        build-essential \
        cmake \
        meson \
        ninja-build \
        pkg-config \
        libdrm-dev \
        git \
        ca-certificates

# kodi build dependencies (Ubuntu 24.04 / noble)
# Ref: https://github.com/xbmc/xbmc/blob/master/docs/README.Ubuntu.md
RUN apt-get install -y --no-install-recommends \
        autoconf \
        automake \
        libtool \
        liblzo2-dev \
        libpng-dev \
        libjpeg-dev \
        libgif-dev \
        python3-dev \
        libudev-dev \
        libxml2-dev \
        libcdio++-dev \
        libcurl4-openssl-dev \
        libpostproc-dev \
        libflatbuffers-dev \
        libfmt-dev \
        libfstrcmp-dev \
        libcec-dev \
        libshairplay-dev \
        libbluetooth-dev \
        libass-dev \
        libssl-dev \
        libasound2-dev \
        libavahi-client-dev \
        libdbus-1-dev \
        libnfs-dev \
        libsmbclient-dev \
        libpcre2-dev \
        libpcre3-dev \
        rapidjson-dev \
        libspdlog-dev \
        libsqlite3-dev \
        libtag1-dev \
        libtinyxml-dev \
        libtinyxml2-dev \
        libgbm-dev \
        libinput-dev \
        libxkbcommon-dev \
        libdisplay-info-dev \
        libgles-dev \
        libmicrohttpd-dev \
        libxslt1-dev \
        libbluray-dev \
        libiso9660-dev \
        libiso9660++-dev \
        liblcms2-dev \
        liblirc-dev \
        libplist-dev \
        libp8-platform-dev \
        default-jre-headless \
        swig

# build rkmpp
RUN cd /workdir && \
    git clone -b jellyfin-mpp --depth=1 https://github.com/nyanmisaka/mpp.git rkmpp && \
    cd rkmpp && \
    mkdir rkmpp_build && \
    cd rkmpp_build && \
    cmake \
        -DCMAKE_INSTALL_PREFIX=/usr \
        -DCMAKE_BUILD_TYPE=Release \
        -DBUILD_SHARED_LIBS=ON \
        -DBUILD_TEST=OFF \
        .. && \
    make -j$(nproc) && \
    make install && \
    make install DESTDIR=/install

# Build RGA
RUN cd /workdir && \
    git clone -b jellyfin-rga --depth=1 https://github.com/nyanmisaka/rk-mirrors.git rkrga && \
    meson setup rkrga rkrga_build \
        --prefix=/usr \
        --libdir=lib/aarch64-linux-gnu \
        --buildtype=release \
        --default-library=shared \
        -Dcpp_args=-fpermissive \
        -Dlibdrm=false \
        -Dlibrga_demo=false && \
    meson configure rkrga_build && \
    ninja -C rkrga_build install && \
    DESTDIR=/install ninja -C rkrga_build install

# build ffmpeg, kodi 21 requires ffmpeg 6.x
# Install into multiarch libdir so these .so replace Ubuntu's system libav*
RUN cd /workdir && \
    git clone --branch 6.1 --depth=1 https://github.com/nyanmisaka/ffmpeg-rockchip ffmpeg && \
    cd ffmpeg && \
    ./configure --prefix=/usr \
        --libdir=/usr/lib/aarch64-linux-gnu \
        --enable-shared \
        --disable-static \
        --enable-gpl \
        --enable-version3 \
        --enable-libdrm \
        --enable-rkmpp \
        --enable-rkrga && \
    make -j$(nproc) && \
    make install && \
    ldconfig && \
    make install DESTDIR=/install

ARG KODI_VERSION

# build kodi
RUN cd /workdir && \
    git clone --branch ${KODI_VERSION} --depth 1 https://github.com/xbmc/xbmc kodi && \
    mkdir -p kodi-build && cd kodi-build && \
    cmake ../kodi \
        -DCMAKE_INSTALL_PREFIX=/usr/ \
        -DCORE_PLATFORM_NAME=gbm \
        -DAPP_RENDER_SYSTEM=gles \
        -DWITH_FFMPEG=ON \
        -DENABLE_INTERNAL_FFMPEG=OFF \
        -DCMAKE_BUILD_TYPE=Release \
        -DENABLE_TESTING=OFF && \
    cmake --build . -- VERBOSE=1 -j$(getconf _NPROCESSORS_ONLN) && \
    make install DESTDIR=/install

FROM ubuntu:noble

ENV DEBIAN_FRONTEND=noninteractive

LABEL maintainer="Christopher L.D. SHEN <shenleidi@gmail.com>"

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
	    ca-certificates \
        fish \
        libdrm2 \
        liblzo2-2 \
        libpng16-16t64 \
        libjpeg-turbo8 \
        libgif7 \
        libpython3.12t64 \
        libcdio++1t64 \
        libcdio19t64 \
        libcurl4t64 \
        libflatbuffers2 \
        libfmt9 \
        libfstrcmp0 \
        libcec6 \
        libshairplay0 \
        libbluetooth3 \
        libass9 \
        libasound2t64 \
        libavahi-client3 \
        libpcre3 \
        libspdlog1.12 \
        libtag1v5 \
        libtinyxml2.6.2v5 \
        libtinyxml2-10 \
        libgbm1 \
        libegl1 \
        libglvnd0 \
        libinput10 \
        libxkbcommon0 \
        libsmbclient0 \
        libdbus-1-3 \
        libnfs14 \
        libdisplay-info1 \
        libgles1 \
        libgles2 \
        libmicrohttpd12t64 \
        libxslt1.1 \
        libbluray2 \
        libiso9660-11t64 \
        libiso9660++0t64 \
        liblcms2-2 \
        libp8-platform2 \
        liblirc0t64 \
        liblirc-client0t64 \
        libssl3t64 \
        libplist-2.0-4 \
        libudfread0 \
        dbus \
        avahi-daemon && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Copy compiled Kodi / FFmpeg / MPP / RGA (overwrites same-path system libs if any)
COPY --from=builder /install/usr /usr
RUN ldconfig

VOLUME ["/usr/share/kodi/portable_data"]

COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]

CMD ["--logging=console", "--portable"]
