# nix-nvidia-deepstream

Nix flake packaging NVIDIA DeepStream SDK (prebuilt binaries) for NixOS.
Supports x86_64 and aarch64 (Jetson).

## Build commands

```bash
nix build .#deepstream_7_1         # DeepStream 7.1 package
nix build .#deepstream_8_0         # DeepStream 8.0 package
nix build .#deepstream_7_1.samples # Sample streams/models/configs
nix build .#deepstream-docker_7_1  # Docker image (7.1)
nix build .#deepstream-docker_8_0  # Docker image (8.0)
nix build .#pyds                   # Python bindings
nix flake check                    # Run evaluation checks
nix develop                        # Dev shell with GStreamer tools
```

## Architecture

- `packages/deepstream/default.nix` — core derivation using `autoPatchelfHook` to patch prebuilt ELF binaries
- `packages/deepstream/sources.nix` — version matrix (URLs per platform, hashes, CUDA version mapping)
- `packages/pyds/default.nix` — Python bindings package (pyds)
- `configs/` — dGPU-adapted sample configs with `@DEEPSTREAM@` placeholder substitution
- `docker/image.nix` — `streamLayeredImage` with HEALTHCHECK, OCI labels, nvidia-container-toolkit
- `modules/nixos.nix` — NixOS module with systemd services + optional Prometheus metrics exporter
- `flake.nix` — entry point: packages, devShell, nixosModule, overlay, checks, apps (multi-system)

## Key patterns

- `autoAddDriverRunpath` adds `/run/opengl-driver/lib` to RUNPATH for driver libs
- `autoPatchelfIgnoreMissingDeps` lists driver-provided and optional SDK libs
- SONAME compat symlinks: `libyaml-cpp.so.0.7` → current, `libjsoncpp.so.25` → current
- `appendRunpaths = [ "$ORIGIN" "${placeholder "out"}/lib" ]` for dlopen'd co-located libs
- `gstreamer.out` (not `gstreamer`) to get plugin libraries (default output is `bin`)
- `passthru.gstPluginPackages` shared across derivation, flake, module, and Docker
- Multi-output: `out` (runtime) and `samples` (sample data) to reduce closure size
- `forEachSystem` pattern for x86_64 + aarch64 support
- `source.${stdenv.hostPlatform.system}` selects per-platform tarball URL/hash

## Testing Docker images

```bash
nix build .#deepstream-docker_7_1 && ./result | docker load
docker run --rm --gpus all deepstream:7.1.0 --version-all
docker run --rm --gpus all --entrypoint gst-inspect-1.0 deepstream:7.1.0 nvinfer
```

## Notes

- `nvv4l2decoder` is Jetson-specific; desktop GPUs use NVDEC via `libnvcuvid`
- dGPU configs in `configs/` avoid decoder issues — use FakeSink or RTSP output
- NGC tarballs are publicly accessible (no auth required)
- Jetson aarch64 hashes are placeholders — need first build on aarch64 to obtain
- pyds stub is installed when prebuilt .so not found in tarball (users use pip or build from source)
