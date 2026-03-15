{
  # VPI 3.2.4 — required by DeepStream 7.1 (SONAME: libnvvpi.so.3)
  "3" = {
    version = "3.2.4";
    x86_64-linux = {
      url = "https://repo.download.nvidia.com/jetson/x86_64/jammy/pool/main/libn/libnvvpi3/libnvvpi3_3.2.4_amd64.deb";
      hash = "sha256-Wip7kUF1Oedgxld/vRSJ3EQX8C5levQrpSie2zci/Rs=";
    };
    aarch64-linux = {
      url = "https://repo.download.nvidia.com/jetson/common/pool/main/libn/libnvvpi3/libnvvpi3_3.2.4_arm64.deb";
      hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    };
  };

  # VPI 4.0.5 — for DeepStream 8.0 (SONAME: libnvvpi.so.4, if needed)
  "4" = {
    version = "4.0.5";
    x86_64-linux = {
      url = "https://repo.download.nvidia.com/jetson/x86_64/noble/pool/main/libn/libnvvpi4/libnvvpi4_4.0.5_amd64.deb";
      hash = "sha256-fG+U2s+dhalWOjmz9/b7bbuFVGIv2DqcYf0XvqY/FXI=";
    };
    aarch64-linux = {
      url = "https://repo.download.nvidia.com/jetson/common/pool/main/libn/libnvvpi4/libnvvpi4_4.0.5_arm64.deb";
      hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    };
  };
}
