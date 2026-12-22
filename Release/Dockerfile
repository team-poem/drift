FROM debian:bookworm-slim AS builder
ARG TARGETARCH
WORKDIR /src
RUN set -eux; extra=""; \
    if [ "$TARGETARCH" = amd64 ]; then extra="g++-mingw-w64-x86-64-posix wine64"; fi; \
    apt-get update && apt-get install -y --no-install-recommends \
      build-essential pkg-config python3 curl ca-certificates libgtk-3-dev libxss-dev \
      libxrandr-dev libcurl4-openssl-dev xvfb xauth fonts-dejavu-core $extra
COPY Desktop/prepare.sh Desktop/update_prepare.sh Desktop/
RUN sh Desktop/prepare.sh
COPY Source/*.h Source/Info.plist Source/
COPY Desktop/ Desktop/
RUN set -eux; make -C Desktop -j4 test; \
    xvfb-run -a ./build/desktop/linux/drift --smoke-test; \
    mkdir /out; cp build/desktop/linux/drift /out/
RUN set -eux; if [ "$TARGETARCH" = amd64 ]; then \
    make -C Desktop -j4 PLATFORM=windows all build-tests; \
    cd build/desktop/windows; \
    WINEDEBUG=-all xvfb-run -a sh -ec 'win=/usr/lib/wine/wine64; \
      "$win" ./Drift.exe --self-test; "$win" ./test.exe; "$win" ./usage-test.exe; \
      "$win" ./update-test.exe; "$win" ./Drift.exe --smoke-test'; \
    cp Drift.exe /out/; fi

FROM scratch
COPY --from=builder /out/ /
