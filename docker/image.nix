{ pkgs, deepstream }:

let
  gstPluginPath = pkgs.lib.makeSearchPath "lib/gstreamer-1.0"
    (deepstream.passthru.gstPluginPackages ++ [ deepstream ]);

  # Light healthcheck — verify the binary exists and is executable
  # (avoids loading CUDA, which would fail without --gpus all)
  healthcheck = pkgs.writeShellScript "healthcheck" ''
    test -x ${deepstream}/bin/deepstream-app
  '';
in
pkgs.dockerTools.streamLayeredImage {
  name = "deepstream";
  tag = deepstream.version;

  contents = [
    deepstream
    pkgs.dockerTools.fakeNss
    pkgs.bashInteractive
    pkgs.coreutils
    pkgs.gst_all_1.gstreamer.bin
  ] ++ deepstream.passthru.gstPluginPackages;

  config = {
    Env = [
      "NVIDIA_VISIBLE_DEVICES=all"
      "NVIDIA_DRIVER_CAPABILITIES=compute,utility,video"
      "GST_PLUGIN_SYSTEM_PATH_1_0=${gstPluginPath}"
      "LD_LIBRARY_PATH=${deepstream}/lib"
      "FONTCONFIG_FILE=${pkgs.fontconfig.out}/etc/fonts/fonts.conf"
    ];
    Entrypoint = [ "${deepstream}/bin/deepstream-app" ];
    WorkingDir = "${deepstream}/share/deepstream";
    Healthcheck = {
      Test = [ "CMD" "${healthcheck}" ];
      Interval = 30000000000; # 30s in nanoseconds
      Timeout = 10000000000;  # 10s
      Retries = 3;
    };
    Labels = {
      "org.opencontainers.image.title" = "NVIDIA DeepStream SDK";
      "org.opencontainers.image.version" = deepstream.version;
      "org.opencontainers.image.description" = "GStreamer-based streaming analytics toolkit (Nix-built)";
      "org.opencontainers.image.source" = "https://github.com/ej/nix-nvidia-deepstream";
    };
  };
}
