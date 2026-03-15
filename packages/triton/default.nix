# NVIDIA Triton Inference Server library for DeepStream.
#
# Provides libtritonserver.so and the TensorRT backend, extracted from the
# official NGC Docker image (nvcr.io/nvidia/deepstream).
#
# Triton is only distributed via Docker images — no standalone tarball or deb
# exists. This package uses a fixed-output derivation that fetches the library
# layer directly from the NGC OCI registry (anonymous, no API key needed).
#
# Required by DeepStream's nvinferserver plugin for high-performance
# multi-model and ensemble inference.
{
  lib,
  stdenv,
  autoPatchelfHook,
  autoAddDriverRunpath,
  curl,
  jq,
  cacert,
  numactl,
  openssl,
  libxml2,
  zlib,
  cudaPackages,
  source,
}:

let
  # Fetch the OCI layer containing /opt/tritonserver/ from NGC registry.
  # This is a fixed-output derivation: networking is allowed, output is
  # verified by hash for reproducibility.
  tritonLayer = stdenv.mkDerivation {
    name = "triton-server-${source.version}-layer";

    outputHashMode = "flat";
    outputHashAlgo = "sha256";
    outputHash = source.${stdenv.hostPlatform.system}.layerHash;

    nativeBuildInputs = [ curl jq ];

    builder = builtins.toFile "fetch-triton-layer.sh" ''
      source $stdenv/setup
      # Get anonymous token from NGC registry
      TOKEN=$(curl -sf "$tokenUrl" | jq -r '.token')
      if [ -z "$TOKEN" ]; then
        echo "ERROR: Failed to get NGC registry token" >&2
        exit 1
      fi
      # Fetch the specific OCI layer containing libtritonserver.so
      curl -sfL -H "Authorization: Bearer $TOKEN" \
        -o "$out" \
        "$layerUrl"
    '';

    tokenUrl = "https://nvcr.io/proxy_auth?scope=repository:nvidia/deepstream:pull";
    layerUrl = source.${stdenv.hostPlatform.system}.layerUrl;

    SSL_CERT_FILE = "${cacert}/etc/ssl/certs/ca-bundle.crt";

    impureEnvVars = lib.fetchers.proxyImpureEnvVars;
  };
in
stdenv.mkDerivation {
  pname = "triton-server";
  inherit (source) version;

  src = tritonLayer;

  nativeBuildInputs = [
    autoPatchelfHook
    autoAddDriverRunpath
  ];

  buildInputs = [
    (lib.getLib stdenv.cc.cc)
    numactl
    openssl
    (lib.getLib libxml2)
    zlib
    curl
    cudaPackages.cuda_cudart
    cudaPackages.tensorrt
  ];

  autoPatchelfIgnoreMissingDeps = [
    # Driver libs resolved at runtime
    "libcuda.so.1"
    "libnvidia-ml.so.1"
    # CUPTI — optional profiling
    "libcupti.so.12"
    # SONAME mismatch — compat symlink created in installPhase
    "libxml2.so.2"
  ];

  dontUnpack = true;

  postFixup = ''
    # Remove optional CUPTI profiling dep from TensorRT backend
    patchelf --remove-needed libcupti.so.12 $out/lib/triton/backends/tensorrt/libtriton_tensorrt.so
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/lib/triton/backends/tensorrt

    # Extract libtritonserver.so from the layer
    tar xzf $src -C $out/lib --strip-components=3 \
      opt/tritonserver/lib/libtritonserver.so

    # Extract TensorRT backend
    tar xzf $src -C $out/lib/triton/backends/tensorrt --strip-components=4 \
      opt/tritonserver/backends/tensorrt/libtriton_tensorrt.so || true

    # SONAME compat symlink: triton was built against libxml2.so.2 (Ubuntu 22.04),
    # nixpkgs provides libxml2.so.16 (same ABI, new-style SONAME)
    ln -s ${lib.getLib libxml2}/lib/libxml2.so $out/lib/libxml2.so.2

    # Stub libdcgm.so.3 — DCGM is only used for GPU metrics/monitoring,
    # not needed for inference. Without a stub, the dynamic linker fails
    # with "undefined symbol: dcgmGetDeviceAttributes" when loading
    # libtritonserver.so. All functions return error codes (non-zero).
    cat > /tmp/dcgm_stub.c << 'STUB'
    typedef int dcgm_return_t;
    #define DCGM_ST_NOT_SUPPORTED 0xfffffffe
    dcgm_return_t dcgmConnect(void *a, void *b) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmDisconnect(void *a) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmFieldGroupCreate(void *a, int b, void *c, void *d, void *e) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmGetAllDevices(void *a, void *b, void *c) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmGetDeviceAttributes(void *a, int b, void *c) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmGetLatestValuesForFields(void *a, int b, void *c, int d, void *e, void *f) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmGroupCreate(void *a, int b, void *c, void *d) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmGroupDestroy(void *a, void *b) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmInit(void) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmShutdown(void) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmStartEmbedded(int a, void *b) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmStopEmbedded(void *a) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmUpdateAllFields(void *a, int b) { return DCGM_ST_NOT_SUPPORTED; }
    dcgm_return_t dcgmWatchFields(void *a, void *b, void *c, double d, double e, int f) { return DCGM_ST_NOT_SUPPORTED; }
    const char* errorString(int e) { return "DCGM not available"; }
    STUB
    $CC -shared -o $out/lib/libdcgm.so.3 /tmp/dcgm_stub.c -Wl,-soname,libdcgm.so.3

    if [ ! -f "$out/lib/libtritonserver.so" ]; then
      echo "ERROR: libtritonserver.so not found in layer" >&2
      echo "Layer contents:"
      tar tzf $src | head -20
      exit 1
    fi

    runHook postInstall
  '';

  meta = {
    description = "NVIDIA Triton Inference Server library for DeepStream nvinferserver plugin";
    homepage = "https://developer.nvidia.com/triton-inference-server";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" ];
  };
}
