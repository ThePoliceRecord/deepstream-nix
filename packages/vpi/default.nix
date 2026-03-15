# NVIDIA VPI (Vision Programming Interface) — GPU-accelerated computer vision.
#
# Extracted from the official deb package distributed via NVIDIA's Jetson apt repo.
# VPI is required by DeepStream's tracker (libnvds_nvmultiobjecttracker.so) and
# CAN matcher (libnvds_vpicanmatch.so).
#
# VPI uses dlopen for CUDA/cuDNN/TensorRT backends at runtime — the library itself
# only links against glibc.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  autoAddDriverRunpath,
  source,
}:

stdenv.mkDerivation {
  pname = "nvidia-vpi";
  inherit (source) version;

  src = fetchurl {
    inherit (source.${stdenv.hostPlatform.system}) url hash;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    autoAddDriverRunpath
  ];

  # VPI only links against glibc — all CUDA/cuDNN deps are dlopen'd at runtime
  buildInputs = [
    (lib.getLib stdenv.cc.cc)
  ];

  autoPatchelfIgnoreMissingDeps = [
    "libcuda.so.1"
    "libnvidia-ml.so.1"
  ];

  unpackPhase = ''
    runHook preUnpack
    ar x $src
    tar xf data.tar.*
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    local vpiRoot
    vpiRoot=$(find . -type d -name "lib" -path "*/nvidia/vpi*" | head -1)
    if [ -z "$vpiRoot" ]; then
      # Try alternative layout
      vpiRoot=$(find . -type d -name "lib64" -path "*/nvidia/vpi*" | head -1)
    fi

    if [ -z "$vpiRoot" ]; then
      echo "ERROR: Could not find VPI lib directory" >&2
      find . -name "libnvvpi*" -type f
      exit 1
    fi

    mkdir -p $out/lib

    # Find and install the main library + symlinks
    find "$vpiRoot" -name "libnvvpi.so*" -exec cp -a {} $out/lib/ \;

    # Also install any backend plugins if present
    find "$vpiRoot" -name "*.so*" ! -name "libnvvpi.so*" -exec cp -a {} $out/lib/ \; 2>/dev/null || true

    runHook postInstall
  '';

  meta = {
    description = "NVIDIA Vision Programming Interface — GPU-accelerated computer vision";
    homepage = "https://developer.nvidia.com/embedded/vpi";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
}
