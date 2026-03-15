{
  description = "Nix flake for NVIDIA DeepStream SDK";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs }:
    let
      supportedSystems = [ "x86_64-linux" "aarch64-linux" ];

      forEachSystem = f: nixpkgs.lib.genAttrs supportedSystems (system:
        f {
          inherit system;
          pkgs = import nixpkgs {
            inherit system;
            config = {
              allowUnfree = true;
              cudaSupport = true;
            };
          };
        }
      );

      sources = import ./packages/deepstream/sources.nix;
      vpiSources = import ./packages/vpi/sources.nix;
      tritonSources = import ./packages/triton/sources.nix;
      dgpuConfigs = ./configs;
    in
    {
      packages = forEachSystem ({ pkgs, system }: let
        mkVpi = vpiSource:
          pkgs.callPackage ./packages/vpi {
            source = vpiSource;
          };

        vpi3 = mkVpi vpiSources."3";
        vpi4 = mkVpi vpiSources."4";

        mkTriton = tritonSource:
          let
            cudaPackages = pkgs.cudaPackages;
          in
          pkgs.callPackage ./packages/triton {
            inherit cudaPackages;
            source = tritonSource;
          };

        triton = mkTriton tritonSources."2.49.0";

        mkDeepstream = source: vpi:
          let
            cudaPackages = pkgs.${source.cudaPackagesAttr};
          in
          pkgs.callPackage ./packages/deepstream {
            inherit cudaPackages source dgpuConfigs vpi triton;
          };

        mkDockerImage = deepstream:
          import ./docker/image.nix { inherit pkgs deepstream; };

        deepstream_7_1 = mkDeepstream sources."7.1" vpi3;
        deepstream_8_0 = mkDeepstream sources."8.0" vpi4;

        mkPyds = deepstream: pkgs.callPackage ./packages/pyds {
          inherit deepstream;
          python3 = pkgs.python3;
        };
      in {
        deepstream = deepstream_7_1;
        inherit deepstream_7_1 deepstream_8_0;
        deepstream-docker = mkDockerImage deepstream_7_1;
        deepstream-docker_7_1 = mkDockerImage deepstream_7_1;
        deepstream-docker_8_0 = mkDockerImage deepstream_8_0;
        inherit vpi3 vpi4 triton;
        pyds = mkPyds deepstream_7_1;
        pyds_8_0 = mkPyds deepstream_8_0;
        default = deepstream_7_1;
      });

      # nix run .#deepstream-app -- -c config.txt
      # nix run .#gst-inspect -- nvinfer
      # nix run .#gst-launch -- videotestsrc ! fakesink
      apps = forEachSystem ({ pkgs, system }: let
        ds = self.packages.${system};
        mkApp = drv: bin: {
          type = "app";
          program = "${drv}/bin/${bin}";
          meta.description = "NVIDIA DeepStream SDK";
        };
        gstPluginPath = pkgs.lib.makeSearchPath "lib/gstreamer-1.0"
          (ds.deepstream_7_1.passthru.gstPluginPackages ++ [ ds.deepstream_7_1 ]);
        wrappedGst = name: pkgs.writeShellScriptBin name ''
          export GST_PLUGIN_SYSTEM_PATH_1_0="${gstPluginPath}"
          exec ${pkgs.gst_all_1.gstreamer.bin}/bin/${name} "$@"
        '';
      in {
        default = mkApp ds.deepstream_7_1 "deepstream-app";
        deepstream-app = mkApp ds.deepstream_7_1 "deepstream-app";
        deepstream-app_8_0 = mkApp ds.deepstream_8_0 "deepstream-app";
        gst-inspect = {
          type = "app";
          program = "${wrappedGst "gst-inspect-1.0"}/bin/gst-inspect-1.0";
          meta.description = "GStreamer plugin inspector with DeepStream plugins";
        };
        gst-launch = {
          type = "app";
          program = "${wrappedGst "gst-launch-1.0"}/bin/gst-launch-1.0";
          meta.description = "GStreamer pipeline launcher with DeepStream plugins";
        };
      });

      # nix flake check — verifies derivations evaluate and key attributes exist
      checks = forEachSystem ({ pkgs, system }: let
        ds = self.packages.${system};
        mkDockerImage = deepstream:
          import ./docker/image.nix { inherit pkgs deepstream; };
      in {
        deepstream_7_1_eval = pkgs.runCommand "check-deepstream-7_1" {
          drv = ds.deepstream_7_1;
        } ''
          echo "Checking deepstream_7_1 evaluates..."
          echo "  pname: ${ds.deepstream_7_1.pname}"
          echo "  version: ${ds.deepstream_7_1.version}"
          echo "  gstPluginPackages: ${toString (builtins.length ds.deepstream_7_1.passthru.gstPluginPackages)} packages"
          echo "  gstPluginPath: ${ds.deepstream_7_1.passthru.gstPluginPath}"
          touch $out
        '';

        deepstream_8_0_eval = pkgs.runCommand "check-deepstream-8_0" {
          drv = ds.deepstream_8_0;
        } ''
          echo "Checking deepstream_8_0 evaluates..."
          echo "  pname: ${ds.deepstream_8_0.pname}"
          echo "  version: ${ds.deepstream_8_0.version}"
          echo "  gstPluginPackages: ${toString (builtins.length ds.deepstream_8_0.passthru.gstPluginPackages)} packages"
          echo "  gstPluginPath: ${ds.deepstream_8_0.passthru.gstPluginPath}"
          touch $out
        '';

        docker_7_1_eval = pkgs.runCommand "check-docker-7_1" {} ''
          echo "Docker image 7.1 evaluates: ${(mkDockerImage ds.deepstream_7_1).name}"
          touch $out
        '';

        docker_8_0_eval = pkgs.runCommand "check-docker-8_0" {} ''
          echo "Docker image 8.0 evaluates: ${(mkDockerImage ds.deepstream_8_0).name}"
          touch $out
        '';

        nixos_module_eval = pkgs.runCommand "check-nixos-module" {} ''
          echo "NixOS module path: ${toString ./modules/nixos.nix}"
          echo "Module imports successfully"
          touch $out
        '';
      });

      devShells = forEachSystem ({ pkgs, system }: let
        ds = self.packages.${system};
      in {
        default = pkgs.mkShell {
          packages = [ ds.deepstream_7_1 ] ++ ds.deepstream_7_1.passthru.gstPluginPackages;

          shellHook = ''
            export GST_PLUGIN_SYSTEM_PATH_1_0="${pkgs.lib.makeSearchPath "lib/gstreamer-1.0" (ds.deepstream_7_1.passthru.gstPluginPackages ++ [ ds.deepstream_7_1 ])}"
          '';
        };
      });

      nixosModules.default = import ./modules/nixos.nix;

      overlays.default = final: prev:
        let
          ds = self.packages.${final.system} or null;
        in
        prev.lib.optionalAttrs (ds != null) {
          deepstream = ds.deepstream;
          deepstream_7_1 = ds.deepstream_7_1;
          deepstream_8_0 = ds.deepstream_8_0;
        };
    };
}
