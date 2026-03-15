# nix-nvidia-deepstream

Nix flake for packaging [NVIDIA DeepStream SDK](https://developer.nvidia.com/deepstream-sdk) — a GStreamer-based streaming analytics toolkit with 40+ GPU-accelerated plugins for video AI pipelines.

Supports **x86_64** (desktop/server) and **aarch64** (Jetson) Linux.

## Quick start

```bash
# Build DeepStream 7.1
nix build .#deepstream_7_1

# Enter dev shell with all GStreamer tools
nix develop

# Inspect DeepStream plugins
nix run .#gst-inspect -- nvinfer

# Run a pipeline
nix run .#gst-launch -- videotestsrc ! nvvideoconvert ! fakesink
```

## Packages

| Package | Description |
|---|---|
| `deepstream` / `deepstream_7_1` | DeepStream 7.1 (CUDA 12.6) |
| `deepstream_8_0` | DeepStream 8.0 (CUDA 12.8) |
| `deepstream-docker` / `deepstream-docker_7_1` | Docker image for DS 7.1 |
| `deepstream-docker_8_0` | Docker image for DS 8.0 |
| `pyds` / `pyds_8_0` | Python bindings for DeepStream metadata |

### Multi-output

Each DeepStream package has two outputs:

- **`out`** (default) — runtime libraries, GStreamer plugins, binaries, dGPU configs
- **`samples`** — sample streams, models, configs, and source code (~1.5 GB)

```bash
# Build only the runtime
nix build .#deepstream_7_1

# Access samples
nix build .#deepstream_7_1.samples
```

### Platform support

Both `x86_64-linux` and `aarch64-linux` (Jetson) are supported. The flake automatically selects the correct tarball for your platform. Jetson hashes are placeholders until first build on aarch64.

## Apps

```bash
nix run .#deepstream-app -- -c config.txt      # Run deepstream-app (7.1)
nix run .#deepstream-app_8_0 -- -c config.txt  # Run deepstream-app (8.0)
nix run .#gst-inspect -- nvinfer               # Inspect plugins
nix run .#gst-launch -- <pipeline>             # Launch a pipeline
```

## Python bindings

```bash
nix build .#pyds
```

The `pyds` package provides Python access to DeepStream metadata structures (batch, frame, object). If the prebuilt `pyds.so` is not found in the SDK tarball, a stub is installed that directs users to `pip install pyds-ext` or build from source via [deepstream_python_apps](https://github.com/NVIDIA-AI-IOT/deepstream_python_apps).

## Docker

```bash
# Build and load image
nix build .#deepstream-docker_7_1
./result | docker load

# Run with GPU access (requires nvidia-container-toolkit)
docker run --rm --gpus all deepstream:7.1.0 --version-all

# Inspect plugins
docker run --rm --gpus all --entrypoint gst-inspect-1.0 deepstream:7.1.0 nvinfer

# Run a headless pipeline
docker run --rm --gpus all --entrypoint bash deepstream:7.1.0 -c \
  "gst-launch-1.0 videotestsrc num-buffers=100 ! nvvideoconvert ! fakesink"
```

The Docker image includes:
- HEALTHCHECK via `deepstream-app --version-all`
- OCI labels (title, version, description, source)
- nvidia-container-toolkit env vars (`NVIDIA_VISIBLE_DEVICES`, `NVIDIA_DRIVER_CAPABILITIES`)

## dGPU sample configs

Pre-configured configs for desktop GPUs (headless, no display required) are installed to `$out/share/deepstream/configs/`:

| Config | Description |
|---|---|
| `dgpu-headless-single.txt` | Single source, primary inference, FakeSink |
| `dgpu-headless-multi.txt` | 4 sources, primary + secondary inference, tracker, FakeSink |
| `dgpu-rtsp-output.txt` | Single source, inference + tracker, RTSP output on port 8554 |

```bash
deepstream-app -c $(nix build .#deepstream_7_1 --print-out-paths)/share/deepstream/configs/dgpu-headless-single.txt
```

> **Note:** The original NVIDIA sample configs use `nvv4l2decoder` which is Jetson-specific. On desktop GPUs (dGPU), DeepStream uses NVDEC via `libnvcuvid`. The dGPU configs avoid this issue.

## NixOS module

```nix
{
  inputs.deepstream.url = "github:ej/nix-nvidia-deepstream";

  outputs = { self, nixpkgs, deepstream }: {
    nixosConfigurations.myhost = nixpkgs.lib.nixosSystem {
      modules = [
        deepstream.nixosModules.default
        {
          services.deepstream = {
            enable = true;
            package = deepstream.packages.x86_64-linux.deepstream_7_1;

            applications.traffic-monitor = {
              configFile = ./my-deepstream-config.txt;
              autoStart = true;
            };

            # Optional: Prometheus metrics exporter
            prometheus = {
              enable = true;
              port = 9402;  # default
            };
          };
        }
      ];
    };
  };
}
```

The module:
- Asserts NVIDIA drivers are enabled
- Enables `hardware.graphics`
- Sets `GST_PLUGIN_SYSTEM_PATH_1_0` in session variables
- Creates a systemd service per application with basic hardening
- Optional Prometheus metrics exporter (GPU utilization, memory, temperature, process stats)

### Prometheus metrics

When `services.deepstream.prometheus.enable = true`, a metrics exporter runs on the configured port (default 9402) exposing:

| Metric | Description |
|---|---|
| `deepstream_gpu_utilization_percent` | GPU compute utilization |
| `deepstream_gpu_memory_used_mib` | GPU memory usage |
| `deepstream_gpu_temperature_celsius` | GPU temperature |
| `deepstream_gpu_power_watts` | GPU power draw |
| `deepstream_running_instances` | Number of running deepstream-app processes |
| `deepstream_process_rss_kib` | Resident memory per deepstream process |

## Overlay

```nix
{
  nixpkgs.overlays = [ deepstream.overlays.default ];
}
# Then use pkgs.deepstream, pkgs.deepstream_7_1, pkgs.deepstream_8_0
```

## Dev shell

```bash
nix develop
gst-inspect-1.0 nvinfer          # Check DeepStream plugins
gst-inspect-1.0 | grep nvds      # List all DS plugins
gst-launch-1.0 videotestsrc ! nvvideoconvert ! fakesink
```

## Checks

```bash
nix flake check  # Verifies all derivations evaluate correctly
```

## Requirements

- **NixOS**: NVIDIA drivers via `services.xserver.videoDrivers = [ "nvidia" ]`
- **Docker**: [nvidia-container-toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/)
- **Hardware**: NVIDIA GPU with CUDA compute capability 5.0+ (Maxwell or newer)
- **Jetson**: JetPack 6.x (DS 7.1) or JetPack 7.0 (DS 8.0)
