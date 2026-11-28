# SocialDL Native Builds

Self-contained build scripts for compiling **FFmpeg** (trimmed for SocialDL) and **Node.js** Android `jniLibs` (`lib<name>.so` + `lib<name>.zip.so`) across all 4 Android ABIs (`arm64-v8a`, `armeabi-v7a`, `x86`, `x86_64`) using `termux/package-builder` in Docker.

## Prerequisites

- Linux host with **Docker** and **git** installed
- Current user able to run `docker` without root (`sudo usermod -aG docker "$USER"`, then re-login)

## Quickstart

```bash
git clone <this-repo-url> socialdl-builds
cd socialdl-builds

# 1. Check Docker, clone termux-packages, install scripts/recipes, and start the container
./setup.sh

# 2. Build both FFmpeg and Node.js for all 4 ABIs
./build_all.sh
```

### Build Options

```bash
./build_all.sh                  # Build both FFmpeg and Node.js (all 4 ABIs)
./build_all.sh ffmpeg           # Build FFmpeg only (all 4 ABIs)
./build_all.sh node             # Build Node.js only (all 4 ABIs)
./build_all.sh node aarch64     # Build Node.js for arm64-v8a only
```

Run detached in the background:

```bash
nohup ./build_all.sh > logs/build_all.log 2>&1 < /dev/null &
tail -f logs/build_all.log
```

## Outputs

- `./ffmpeg/jniLibs/{arm64-v8a,armeabi-v7a,x86,x86_64}/` (`libffmpeg.so`, `libffprobe.so`, `libffmpeg.zip.so`)
- `./node/jniLibs/{arm64-v8a,armeabi-v7a,x86,x86_64}/` (`libnode.so`, `libnode.zip.so`, `manifest.json`)

Every bundle is stripped (`llvm-strip`), 16 KB ELF page-aligned (`patchelf --page-size 16384`), SONAME-isolated, and `DT_NEEDED`-verified.

## GitHub Actions (Parallel Cloud Builds)

Push this repo to GitHub and trigger any workflow from the **Actions** tab:

- **Build All (FFmpeg + Node.js)** (`build-all.yml`) — builds all 4 ABIs for both FFmpeg and Node.js in parallel (8 runners)
- **Build FFmpeg** (`build-ffmpeg.yml`) — builds all 4 ABIs (or a single ABI via dropdown) and uploads `ffmpeg-<abi>-jnilibs` artifacts
- **Build Node.js** (`build-node.yml`) — builds all 4 ABIs (or a single ABI via dropdown) and uploads `node-<abi>-jnilibs` artifacts
