# cpp23-web workspace image — isolated dev/build environment for C++23 + Emscripten WASM + Protobuf + TypeScript/React/Playwright projects.
# Toolchain policy: pin at build time; the image name+tag is the project's environment lock.
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive

ARG CMAKE_VERSION=4.5.1
ARG NODE_VERSION=24.23.0
ARG PNPM_VERSION=12.25.1
ARG BUF_VERSION=1.75.0
ARG EMSDK_VERSION=7.0.1
ARG PLAYWRIGHT_VERSION=1.65.1

# 1. Core C++23 toolchains (GCC 15.2+, Clang 21.1+, Ninja), sanitizer runtimes, libraries, and utilities
RUN apt-get update && apt-get install -y --no-install-recommends \
        gcc g++ \
        clang clang-format clang-tidy lld llvm libclang-rt-21-dev \
        ninja-build make gdb pkg-config \
        libasan8 libtsan2 libubsan1 \
        libboost-dev libssl-dev zlib1g-dev \
        libsqlite3-dev sqlite3 \
        protobuf-compiler libprotobuf-dev \
        nlohmann-json3-dev catch2 libeigen3-dev \
        python3 git jq curl ca-certificates xz-utils unzip \
    && rm -rf /var/lib/apt/lists/*

# 1b. CMake 4.x (pinned upstream Kitware release >= 4.3.4 for clean Emscripten support)
RUN curl -fsSL "https://github.com/Kitware/CMake/releases/download/v${CMAKE_VERSION}/cmake-${CMAKE_VERSION}-linux-x86_64.tar.gz" -o /tmp/cmake.tar.gz \
    && tar -xzf /tmp/cmake.tar.gz -C /usr/local --strip-components=1 \
    && rm -f /tmp/cmake.tar.gz

# 2. Node.js 24 LTS & pnpm 12.x (pinned upstream release)
RUN curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-x64.tar.xz" -o /tmp/node.tar.xz \
    && tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 \
    && rm -f /tmp/node.tar.xz \
    && npm install -g "pnpm@${PNPM_VERSION}" \
    && rm -rf /root/.npm /tmp/npm-*

# 3. buf CLI (pinned upstream release)
RUN curl -fsSL "https://github.com/bufbuild/buf/releases/download/v${BUF_VERSION}/buf-Linux-x86_64" -o /usr/local/bin/buf \
    && chmod 0755 /usr/local/bin/buf

# 4. Emscripten SDK (pinned release) with pre-warmed, non-root-accessible cache
ENV EMSDK=/opt/emsdk \
    EM_CONFIG=/opt/emsdk/.emscripten \
    EM_CACHE=/opt/emsdk/upstream/emscripten/cache \
    PATH="/usr/local/bin:/opt/emsdk:/opt/emsdk/upstream/emscripten:${PATH}"

RUN mkdir -p /opt/emsdk \
    && curl -fsSL "https://github.com/emscripten-core/emsdk/archive/refs/tags/${EMSDK_VERSION}.tar.gz" \
        | tar -xz -C /opt/emsdk --strip-components=1 \
    && /opt/emsdk/emsdk install "${EMSDK_VERSION}" \
    && /opt/emsdk/emsdk activate "${EMSDK_VERSION}" \
    && mkdir -p "${EM_CACHE}" \
    && printf '#include <expected>\n#include <cstdint>\nextern "C" int32_t add(int32_t a, int32_t b){ std::expected<int32_t, int> r = a + b; return r.value(); }\n' > /tmp/em_warm.cpp \
    && em++ -std=c++23 -O2 /tmp/em_warm.cpp -sMODULARIZE=1 -sEXPORT_ES6=1 -sEXPORTED_FUNCTIONS='["_add"]' -o /tmp/em_warm.mjs \
    && em++ -std=c++23 -O0 /tmp/em_warm.cpp -o /tmp/em_warm_dbg.js \
    && rm -f /tmp/em_warm.cpp /tmp/em_warm.mjs /tmp/em_warm.wasm /tmp/em_warm_dbg.js /tmp/em_warm_dbg.wasm \
    && chmod -R a+rX /opt/emsdk \
    && chmod -R a+rwX "${EM_CACHE}"

# 5. Playwright system dependencies and preinstalled Chromium/Firefox browsers
ENV PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers
RUN mkdir -p "${PLAYWRIGHT_BROWSERS_PATH}" \
    && npx --yes "playwright@${PLAYWRIGHT_VERSION}" install-deps chromium firefox \
    && npx --yes "playwright@${PLAYWRIGHT_VERSION}" install chromium firefox \
    && chmod -R a+rX "${PLAYWRIGHT_BROWSERS_PATH}" \
    && rm -rf /var/lib/apt/lists/* /root/.npm /tmp/npm-* /tmp/playwright-*

# 6. Build-time toolchain smoke check (C++23 GCC + Clang, WASM Emscripten, Protobuf/buf, SQLite, Node/pnpm)
RUN set -eux; \
    g++ --version | head -1; \
    clang++ --version | head -1; \
    clang-format --version; \
    clang-tidy --version | head -2; \
    cmake --version | head -1; \
    ninja --version; \
    emcc --version | head -1; \
    protoc --version; \
    buf --version; \
    sqlite3 --version; \
    node --version; \
    pnpm --version; \
    mkdir -p /tmp/smoke && cd /tmp/smoke; \
    printf '#include <expected>\n#include <iostream>\nint main(){ std::expected<int,int> v = 42; return v.value() == 42 ? 0 : 1; }\n' > smoke.cpp; \
    g++ -std=c++23 -Wall -Wextra -Werror smoke.cpp -o smoke_gcc && ./smoke_gcc; \
    clang++ -std=c++23 -Wall -Wextra -Werror smoke.cpp -o smoke_clang && ./smoke_clang; \
    clang++ -std=c++23 -Wall -Wextra -Werror -fsanitize=address,undefined smoke.cpp -o smoke_clang_asan; \
    em++ -std=c++23 -Wall -Wextra -Werror -O2 smoke.cpp -sMODULARIZE=1 -sEXPORT_ES6=1 -o smoke_wasm.mjs; \
    node -e "import('./smoke_wasm.mjs').then(m => m.default()).then(() => process.exit(0))"; \
    printf 'cmake_minimum_required(VERSION 4.0)\nproject(smoke_wasm LANGUAGES CXX)\nset(CMAKE_CXX_STANDARD 23)\nadd_executable(smoke_wasm smoke.cpp)\n' > CMakeLists.txt; \
    cmake -G Ninja -S . -B build_wasm -DCMAKE_TOOLCHAIN_FILE=/opt/emsdk/upstream/emscripten/cmake/Modules/Platform/Emscripten.cmake && cmake --build build_wasm; \
    printf 'syntax = "proto3";\npackage smoke;\nmessage Ping { string msg = 1; }\n' > smoke.proto; \
    protoc --cpp_out=. smoke.proto; \
    test -f smoke.pb.h && test -f smoke.pb.cc; \
    test -f /opt/emsdk/upstream/emscripten/cmake/Modules/Platform/Emscripten.cmake; \
    cd / && rm -rf /tmp/smoke

WORKDIR /work
CMD ["/bin/bash"]
