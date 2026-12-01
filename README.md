# ws-workspaces / cpp23-web

The complete, isolated containerized dev/build environment for C++23 + Emscripten WASM + Protobuf + TypeScript/React/Playwright web projects. Hosted as its own repository in the `ws-workspaces` organisation and cloned directly into `$WS_ROOT/ws-workspaces/cpp23-web/`. A workspace is never a build dependency of project code — it is the environment the project's canonical `scripts/` commands run in so the host machine stays completely clean.

## Image (`ws-workspaces-cpp23-web:latest`)

- **Base:** `ubuntu:26.04` (Ubuntu 26.04.1 LTS Resolute Raccoon)
- **C++23 Compilers & Sanitizers:**
  - `g++` **15.2.0** (`libstdc++`, `libasan8`, `libtsan2`, `libubsan1`)
  - `clang++` **21.1.8**, `clang-format` **21.1.8**, `clang-tidy` **21.1.8**, `lld` **21.1.8**, `libclang-rt-21-dev`
- **Build System:**
  - `cmake` **4.5.1** (Kitware upstream release — clean Emscripten CMake support with zero warnings)
  - `ninja` **1.13.2**, `make`, `gdb`, `pkg-config` **2.5.1**
- **C++ Libraries (system dev packages):**
  - `libboost-dev` **1.90.0** (Boost.Asio, Boost.Beast v359)
  - `libsqlite3-dev` / `sqlite3` **3.46.1**
  - `protobuf-compiler` (`protoc`) / `libprotobuf-dev` **3.21.12**
  - `nlohmann-json3-dev` **3.11.3**, `catch2` **3.7.1**, `libeigen3-dev` **3.4.0**, `libssl-dev`, `zlib1g-dev`
- **WebAssembly:**
  - Emscripten SDK (`emsdk` / `emcc` / `em++`) **7.0.1** installed in `/opt/emsdk`
  - CMake toolchain file: `/opt/emsdk/upstream/emscripten/cmake/Modules/Platform/Emscripten.cmake`
  - Pre-warmed, world-readable/writable `EM_CACHE=/opt/emsdk/upstream/emscripten/cache` (overridable via `EM_CACHE=/tmp/emcache`)
- **Protobuf / Wire Codegen:**
  - `buf` **1.75.0** (`/usr/local/bin/buf`) + `protoc` **3.21.12**
- **TypeScript / Web UI & E2E:**
  - `node` **v24.23.0** (Node 24 LTS)
  - `pnpm` **12.25.1**
  - Playwright **1.65.1** system dependencies + preinstalled **Chromium** (`chromium-1255`, Chrome for Testing 159.0.8154.6) and **Firefox** (`firefox-1572`, 159.0) under `PLAYWRIGHT_BROWSERS_PATH=/opt/pw-browsers`
- **Utilities:** `python3` **3.14.4**, `git` **2.53.0**, `jq` **1.8.1**, `curl` **8.18.0**, `ca-certificates`

Build and smoke-check (C++23 GCC + Clang, ASan, Emscripten C++23 WASM + CMake/Ninja, Protobuf, and Node/pnpm smoke tests all run at image build time):

```sh
docker build -t ws-workspaces-cpp23-web:latest .
```

## Use

From a project root (the project's `scripts/` wrappers delegate into this automatically when `$WS_WORKSPACE != cpp23-web`):

```sh
$WS_ROOT/ws-workspaces/cpp23-web/run.sh "scripts/build.sh debug"
```

Interactive shell inside the container:

```sh
$WS_ROOT/ws-workspaces/cpp23-web/run.sh
```

Port forwarding or extra Docker flags (e.g. for `dev_ui.sh` or E2E runs):

```sh
WS_DOCKER_ARGS="-p 127.0.0.1:20610:20610" $WS_ROOT/ws-workspaces/cpp23-web/run.sh "scripts/dev_ui.sh"
```

### Runtime Contract (`run.sh`)

- Mounts current working directory (`$(pwd)`) at `/work` and `$WS_ROOT` (default `$HOME/ws`) at `/ws`.
- Runs as host `$(id -u):$(id -g)` (non-root) with `--rm --init --shm-size=1g --security-opt seccomp=unconfined` (enabling TSan ASLR disable, gdb/LSan ptrace, and Chromium `/dev/shm` + sandboxing).
- Sets writable cache/home environment variables: `HOME=/tmp`, `XDG_CACHE_HOME=/tmp/.cache`, `PNPM_HOME=/tmp/.pnpm`, `npm_config_cache=/tmp/.npm`, `EM_CACHE="${EM_CACHE:-/opt/emsdk/upstream/emscripten/cache}"`, `WS_ROOT=/ws`, and `WS_WORKSPACE=cpp23-web`.
- Passes whitespace-delimited `WS_DOCKER_ARGS` to `docker run` when set.

## Notes

- CI runs the same image; the image name + tag (`ws-workspaces-cpp23-web:latest`) is the environment lock.
- All compilers, Emscripten, Protobuf/`buf`, Node/`pnpm`, and Playwright browser dependencies live strictly inside this image — the host machine carries none of them.
