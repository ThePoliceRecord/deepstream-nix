# Python bindings for NVIDIA DeepStream SDK (pyds).
#
# Installs the prebuilt pyds.so from the DeepStream SDK tarball and wraps it
# as a Python package. The bindings provide access to DeepStream metadata
# structures (batch, frame, object) from Python.
#
# For custom builds from source, see: https://github.com/NVIDIA-AI-IOT/deepstream_python_apps
{
  lib,
  python3,
  deepstream,
}:

python3.pkgs.buildPythonPackage {
  pname = "pyds";
  inherit (deepstream) version;
  format = "other";

  # No source — we extract pyds from the DeepStream SDK
  dontUnpack = true;

  buildInputs = [
    deepstream
  ];

  propagatedBuildInputs = with python3.pkgs; [
    numpy
  ];

  installPhase = let
    pythonVersion = python3.pkgs.python.pythonVersion;
  in ''
    runHook preInstall

    local pydsLib
    pydsLib=$(find ${deepstream}/lib \( -name "pyds.so" -o -name "pyds.cpython-*.so" \) | head -1)

    if [ -z "$pydsLib" ]; then
      echo "WARNING: pyds.so not found in DeepStream package."
      echo "The prebuilt bindings may not be included in this SDK version."
      echo "Creating a stub package that imports from pyds-ext (pip)."

      mkdir -p $out/${python3.sitePackages}
      cat > $out/${python3.sitePackages}/pyds.py << 'STUB'
"""
DeepStream Python Bindings stub.

The prebuilt pyds.so was not found in this DeepStream SDK version.
Install the bindings via pip: pip install pyds-ext

Or build from source:
  https://github.com/NVIDIA-AI-IOT/deepstream_python_apps
"""
raise ImportError(
    "pyds native module not found in DeepStream SDK. "
    "Install via: pip install pyds-ext"
)
STUB
    else
      mkdir -p $out/${python3.sitePackages}
      cp "$pydsLib" $out/${python3.sitePackages}/pyds.so
    fi

    runHook postInstall
  '';

  meta = {
    description = "Python bindings for NVIDIA DeepStream SDK metadata access";
    homepage = "https://github.com/NVIDIA-AI-IOT/deepstream_python_apps";
    license = lib.licenses.unfree;
    platforms = deepstream.meta.platforms;
  };
}
