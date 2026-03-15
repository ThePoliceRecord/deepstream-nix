{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  autoAddDriverRunpath,
  makeWrapper,
  cudaPackages,
  gst_all_1,
  glib,
  openssl,
  json-glib,
  libuuid,
  jansson,
  yaml-cpp,
  jsoncpp,
  cairo,
  pango,
  v4l-utils,
  ucx,
  rdkafka,
  mosquitto,
  rabbitmq-c,
  hiredis,
  source,
  vpi,
  triton ? null,
  dgpuConfigs ? null,
}:

let
  gstPluginPackages = with gst_all_1; [
    gstreamer.out
    gst-plugins-base
    gst-plugins-good
    gst-plugins-bad
    gst-plugins-ugly
    gst-libav
    gst-rtsp-server
  ];

  gstPluginPath = lib.makeSearchPath "lib/gstreamer-1.0" gstPluginPackages;
in
stdenv.mkDerivation {
  pname = "deepstream";
  inherit (source) version;

  outputs = [ "out" "samples" ];

  src = fetchurl {
    inherit (source.${stdenv.hostPlatform.system}) url hash;
  };

  nativeBuildInputs = [
    autoPatchelfHook
    autoAddDriverRunpath
    makeWrapper
  ];

  buildInputs = [
    (lib.getLib stdenv.cc.cc)

    # CUDA
    cudaPackages.cuda_cudart
    cudaPackages.tensorrt
    cudaPackages.cudnn
    cudaPackages.libcublas
    cudaPackages.cuda_nvrtc
    cudaPackages.libnpp
    cudaPackages.libcufft
    cudaPackages.libnvjpeg

    # GStreamer
    glib
    json-glib
    cairo
    pango

    # System
    openssl
    libuuid
    jansson
    yaml-cpp
    jsoncpp
    v4l-utils
    ucx
    vpi
  ] ++ lib.optionals (triton != null) [
    triton
  ] ++ [
    rdkafka
    mosquitto
    rabbitmq-c
    hiredis
  ] ++ gstPluginPackages;

  autoPatchelfIgnoreMissingDeps = [
    # NVIDIA driver libs (resolved at runtime via autoAddDriverRunpath)
    "libcuda.so.1"
    "libnvidia-ml.so.1"
    "libnvcuvid.so.1"
    "libnvidia-encode.so.1"
    "librivermax.so.1"

    # SONAME mismatches — compat symlinks created in installPhase
    # (listed here so autoPatchelf doesn't error before we create them)
    "libyaml-cpp.so.0.7"
    "libjsoncpp.so.25"

    # Optional subsystems not available in nixpkgs
    # gRPC/Riva (version-specific SONAMEs differ between DS 7.1 and 8.0)
    "libgrpc++.so.*"
    "libgrpc.so.*"
    "libgpr.so.*"
    "libprotobuf.so.*"
    "libabsl_synchronization.so.*"
    # NVIDIA optional SDKs
    "libNVCVImage.so"
    "libriva_asr.so"
    "librealsense2.so"
    # Platform-specific / unavailable
    "libcurl-gnutls.so.4"
    "libiothub_client.so.1"
    "libdns_sd.so.1"
  ];

  appendRunpaths = [ "$ORIGIN" "${placeholder "out"}/lib" ];

  sourceRoot = ".";

  unpackPhase = ''
    runHook preUnpack
    tar xf $src
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    local dsRoot
    dsRoot=$(find . -type d -name "deepstream-*" -path "*/opt/nvidia/deepstream/*" | head -1)
    if [ -z "$dsRoot" ]; then
      echo "ERROR: Could not find DeepStream directory in tarball" >&2
      exit 1
    fi

    mkdir -p $out/{lib/gstreamer-1.0,bin,share/deepstream}
    mkdir -p $samples/share/deepstream

    # Core libraries
    cp -P "$dsRoot"/lib/*.so* $out/lib/

    # GStreamer plugins
    if [ -d "$dsRoot/lib/gst-plugins" ]; then
      cp -P "$dsRoot"/lib/gst-plugins/*.so $out/lib/gstreamer-1.0/
    fi

    # Binaries
    if [ -d "$dsRoot/bin" ]; then
      cp -a "$dsRoot"/bin/* $out/bin/
    fi

    # Samples and configs → samples output (large, not needed for runtime)
    for dir in samples sources; do
      if [ -d "$dsRoot/$dir" ]; then
        cp -a "$dsRoot/$dir" $samples/share/deepstream/
      fi
    done

    # Service-Maker dev kit (modules, headers, cmake configs, python bindings)
    if [ -d "$dsRoot/service-maker" ]; then
      cp -a "$dsRoot/service-maker" $out/share/deepstream/
    fi

    # Fix hardcoded /opt/nvidia/deepstream/deepstream/ paths in sample configs.
    # Order matters: more specific paths first (gst-plugins before lib).
    find $samples/share/deepstream -type f \( -name "*.txt" -o -name "*.yml" -o -name "*.cfg" -o -name "*.csv" \) \
      -exec sed -i \
        -e "s|/opt/nvidia/deepstream/deepstream/lib/gst-plugins/|$out/lib/gstreamer-1.0/|g" \
        -e "s|/opt/nvidia/deepstream/deepstream/lib/|$out/lib/|g" \
        -e "s|/opt/nvidia/deepstream/deepstream/samples/|$samples/share/deepstream/samples/|g" \
        -e "s|/opt/nvidia/deepstream/deepstream/sources/|$samples/share/deepstream/sources/|g" \
        -e "s|/opt/nvidia/deepstream/deepstream/|$out/share/deepstream/|g" \
        {} +

    # Config files at top level
    find "$dsRoot" -maxdepth 1 \( -name "*.txt" -o -name "*.yml" -o -name "*.cfg" \) \
      -exec cp {} $out/share/deepstream/ \; 2>/dev/null || true

    # SONAME compat symlinks for libraries with minor version mismatches.
    # DS 7.1 was built against yaml-cpp 0.7 and jsoncpp 25; nixpkgs has 0.8/26.
    # ABI is backward compatible within these major versions.
    ln -s ${yaml-cpp}/lib/libyaml-cpp.so $out/lib/libyaml-cpp.so.0.7
    ln -s ${jsoncpp}/lib/libjsoncpp.so $out/lib/libjsoncpp.so.25

    # Remove broken symlinks (sample model engine files that are generated at runtime)
    find $out $samples -type l ! -exec test -e {} \; -print -delete

    runHook postInstall
  '' + lib.optionalString (dgpuConfigs != null) ''
    mkdir -p $out/share/deepstream/configs
    for cfg in ${dgpuConfigs}/*; do
      substitute "$cfg" "$out/share/deepstream/configs/$(basename "$cfg")" \
        --replace-warn "@DEEPSTREAM@" "$out"
    done
  '';

  postFixup = ''
    for bin in $out/bin/*; do
      [ -f "$bin" ] && [ -x "$bin" ] || continue
      wrapProgram "$bin" \
        --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "$out/lib/gstreamer-1.0" \
        --prefix GST_PLUGIN_SYSTEM_PATH_1_0 : "${gstPluginPath}"
    done
  '';

  passthru = {
    inherit gstPluginPackages gstPluginPath;
  };

  meta = {
    description = "NVIDIA DeepStream SDK - GStreamer-based streaming analytics toolkit";
    homepage = "https://developer.nvidia.com/deepstream-sdk";
    license = lib.licenses.unfree;
    platforms = [ "x86_64-linux" "aarch64-linux" ];
  };
}
