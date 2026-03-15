{ config, lib, pkgs, ... }:

let
  cfg = config.services.deepstream;

  gstPluginPath = lib.makeSearchPath "lib/gstreamer-1.0"
    (cfg.package.passthru.gstPluginPackages ++ [ cfg.package ]);
in
{
  options.services.deepstream = {
    enable = lib.mkEnableOption "NVIDIA DeepStream SDK";

    package = lib.mkOption {
      type = lib.types.package;
      description = "The DeepStream package to use.";
    };

    applications = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          configFile = lib.mkOption {
            type = lib.types.path;
            description = "Path to the DeepStream application config file.";
          };

          extraArgs = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Extra arguments to pass to deepstream-app.";
          };

          autoStart = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether to start this application automatically.";
          };
        };
      });
      default = { };
      description = "DeepStream application instances to run as systemd services.";
    };

    prometheus = {
      enable = lib.mkEnableOption "Prometheus metrics exporter for DeepStream";

      port = lib.mkOption {
        type = lib.types.port;
        default = 9402;
        description = "Port for the Prometheus metrics HTTP endpoint.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = builtins.elem "nvidia" config.services.xserver.videoDrivers;
        message = "DeepStream requires NVIDIA drivers. Add \"nvidia\" to services.xserver.videoDrivers.";
      }
    ];

    hardware.graphics.enable = true;

    environment.systemPackages = [ cfg.package ];

    environment.sessionVariables = {
      GST_PLUGIN_SYSTEM_PATH_1_0 = gstPluginPath;
    };

    systemd.services = let
      appServices = lib.mapAttrs' (name: appCfg:
        let
          startScript = pkgs.writeShellScript "deepstream-${name}" ''
            exec ${cfg.package}/bin/deepstream-app \
              -c ${lib.escapeShellArg (toString appCfg.configFile)} \
              ${lib.escapeShellArgs appCfg.extraArgs}
          '';
        in
        lib.nameValuePair "deepstream-${name}" {
          description = "DeepStream application: ${name}";
          wantedBy = lib.optionals appCfg.autoStart [ "multi-user.target" ];
          after = [ "network.target" "nvidia-persistenced.service" ];
          wants = [ "nvidia-persistenced.service" ];

          environment = {
            GST_PLUGIN_SYSTEM_PATH_1_0 = gstPluginPath;
          };

          serviceConfig = {
            Type = "simple";
            ExecStart = "${startScript}";
            Restart = "on-failure";
            RestartSec = 5;
            ProtectHome = true;
            PrivateTmp = true;
            NoNewPrivileges = true;
          };
        }
      ) cfg.applications;

      metricsService = lib.optionalAttrs cfg.prometheus.enable {
        deepstream-metrics = let
          metricsScript = pkgs.writeShellScript "deepstream-metrics" ''
            set -euo pipefail
            PORT=${toString cfg.prometheus.port}

            collect_metrics() {
              # GPU metrics via nvidia-smi
              if command -v nvidia-smi &>/dev/null; then
                nvidia-smi --query-gpu=index,gpu_bus_id,utilization.gpu,utilization.memory,memory.used,memory.total,temperature.gpu,power.draw \
                  --format=csv,noheader,nounits 2>/dev/null | while IFS=', ' read -r idx bus gpu_util mem_util mem_used mem_total temp power; do
                  # Skip [N/A] values from nvidia-smi
                  [ "$gpu_util" = "[N/A]" ] && gpu_util=0
                  [ "$mem_util" = "[N/A]" ] && mem_util=0
                  [ "$mem_used" = "[N/A]" ] && mem_used=0
                  [ "$mem_total" = "[N/A]" ] && mem_total=0
                  [ "$temp" = "[N/A]" ] && temp=0
                  [ "$power" = "[N/A]" ] && power=0
                  echo "deepstream_gpu_utilization_percent{gpu=\"$idx\",bus=\"$bus\"} $gpu_util"
                  echo "deepstream_gpu_memory_utilization_percent{gpu=\"$idx\",bus=\"$bus\"} $mem_util"
                  echo "deepstream_gpu_memory_used_mib{gpu=\"$idx\",bus=\"$bus\"} $mem_used"
                  echo "deepstream_gpu_memory_total_mib{gpu=\"$idx\",bus=\"$bus\"} $mem_total"
                  echo "deepstream_gpu_temperature_celsius{gpu=\"$idx\",bus=\"$bus\"} $temp"
                  echo "deepstream_gpu_power_watts{gpu=\"$idx\",bus=\"$bus\"} $power"
                done
              fi

              # DeepStream process metrics (exact match to avoid false positives)
              local ds_pids
              ds_pids=$(${pkgs.procps}/bin/pgrep -x deepstream-app 2>/dev/null || true)
              local count=0
              for pid in $ds_pids; do
                count=$((count + 1))
                if [ -d "/proc/$pid" ]; then
                  local rss
                  rss=$(awk '/VmRSS/{print $2}' /proc/$pid/status 2>/dev/null || echo 0)
                  echo "deepstream_process_rss_kib{pid=\"$pid\"} $rss"
                fi
              done
              echo "deepstream_running_instances $count"
            }

            # Simple HTTP server using socat
            exec ${pkgs.socat}/bin/socat \
              TCP-LISTEN:$PORT,reuseaddr,fork \
              SYSTEM:"METRICS=\$(collect_metrics); printf 'HTTP/1.1 200 OK\r\nContent-Type: text/plain; version=0.0.4\r\nContent-Length: %d\r\n\r\n%s' \"\''${#METRICS}\" \"\$METRICS\""
          '';
        in {
          description = "Prometheus metrics exporter for DeepStream pipelines";
          wantedBy = [ "multi-user.target" ];
          after = [ "network.target" ];

          serviceConfig = {
            Type = "simple";
            ExecStart = "${metricsScript}";
            Restart = "always";
            RestartSec = 5;
            ProtectHome = true;
            PrivateTmp = true;
            NoNewPrivileges = true;
            SupplementaryGroups = [ "video" ];
          };
        };
      };
    in appServices // metricsService;
  };
}
