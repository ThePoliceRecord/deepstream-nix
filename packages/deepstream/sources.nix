# DeepStream SDK source metadata.
# Hashes are placeholders for Jetson — run `nix build .#deepstream_7_1` on aarch64
# to get the correct hash from the error output, then update here.
{
  "7.1" = {
    version = "7.1.0";
    x86_64-linux = {
      url = "https://api.ngc.nvidia.com/v2/resources/nvidia/deepstream/versions/7.1/files/deepstream_sdk_v7.1.0_x86_64.tbz2";
      hash = "sha256-LEIAmfERv8IQpcahCEiklSKfH9CFwUEQ0heiDB5tVxg=";
    };
    aarch64-linux = {
      url = "https://api.ngc.nvidia.com/v2/resources/nvidia/deepstream/versions/7.1/files/deepstream_sdk_v7.1.0_jetson.tbz2";
      hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    };
    cudaPackagesAttr = "cudaPackages_12_6";
  };

  "8.0" = {
    version = "8.0.0";
    x86_64-linux = {
      url = "https://api.ngc.nvidia.com/v2/resources/nvidia/deepstream/versions/8.0/files/deepstream_sdk_v8.0.0_x86_64.tbz2";
      hash = "sha256-rw+t4AvDokdLd0YGP9znN+1PDgiXLJT90W/Lm7QBvMc=";
    };
    aarch64-linux = {
      url = "https://api.ngc.nvidia.com/v2/resources/nvidia/deepstream/versions/8.0/files/deepstream_sdk_v8.0.0_jetson.tbz2";
      hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
    };
    cudaPackagesAttr = "cudaPackages_12_8";
  };
}
