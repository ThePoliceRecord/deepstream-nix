{
  # Triton Inference Server 2.49.0 — used in DeepStream 7.1 Triton image
  # Extracted from OCI layer of nvcr.io/nvidia/deepstream:7.1-triton-multiarch
  "2.49.0" = {
    version = "2.49.0";
    x86_64-linux = {
      # OCI layer containing /opt/tritonserver/ from the DS 7.1 Triton image
      # amd64 manifest: sha256:257835219407aa67c8af4a535ae820bbabe7d72b50fa4e247cca167364b4b1d1
      layerUrl = "https://nvcr.io/v2/nvidia/deepstream/blobs/sha256:0a747185c88fd05262a20ff50177fe2286330f430d7f913a6cb14f595176074d";
      layerHash = "sha256-CnRxhciP0FJiog/1AXf+IoYzD0MNf5E6bLFPWVF2B00=";
    };
  };
}
