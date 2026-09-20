# pkgs/llama-prism.nix
# PrismML's llama.cpp fork: the only runtime with the ternary hybrid-attention
# kernels for Bonsai 2's PQ2_0/PTQ1_0 packs (stock llama.cpp refuses PQ2_0).
# Pinned to the release the model card names (prism-b10709-9a9394a) and built
# against ROCm for the desktop's Navi 44 GPU (gfx1200).
{
  lib,
  cmake,
  fetchFromGitHub,
  ninja,
  rocmPackages,
  stdenv,
  rocmGpuTargets ? "gfx1200",
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "llama-prism";
  version = "b10709";

  rev = "9a9394a895b96003ca842a6041cb28ac49a108f7";

  src = fetchFromGitHub {
    owner = "PrismML-Eng";
    repo = "llama.cpp";
    inherit (finalAttrs) rev;
    hash = "sha256-KDecY+v9S/193mLGse5EsJPugZR1wxWzOlOU7GuMd5Y=";
  };

  nativeBuildInputs = [cmake ninja];

  buildInputs = with rocmPackages; [clr hipblas rocblas];

  cmakeFlags = [
    (lib.cmakeBool "GGML_NATIVE" false)
    (lib.cmakeBool "GGML_HIP" true)
    (lib.cmakeFeature "CMAKE_HIP_COMPILER" "${rocmPackages.clr.hipClangPath}/clang++")
    (lib.cmakeFeature "CMAKE_HIP_ARCHITECTURES" rocmGpuTargets)
    (lib.cmakeBool "BUILD_SHARED_LIBS" true)
    (lib.cmakeBool "LLAMA_BUILD_SERVER" true)
    (lib.cmakeBool "LLAMA_BUILD_TESTS" false)
    (lib.cmakeBool "LLAMA_BUILD_EXAMPLES" false)
    # API-only: the embedded web UI needs npm or a network fetch at build time.
    (lib.cmakeBool "LLAMA_BUILD_UI" false)
    (lib.cmakeBool "LLAMA_USE_PREBUILT_UI" false)
    (lib.cmakeFeature "LLAMA_BUILD_NUMBER" "10709")
    (lib.cmakeFeature "LLAMA_BUILD_COMMIT" finalAttrs.rev)
  ];

  # The fork ships no release cycle of its own; the pinned upstream rev is its identity.
  passthru = {
    owner = "PrismML-Eng";
    repo = "llama.cpp";
    inherit (finalAttrs) rev;
  };

  meta = {
    description = "PrismML llama.cpp fork with ternary hybrid-attention kernels (PQ2_0/PTQ1_0)";
    homepage = "https://github.com/PrismML-Eng/llama.cpp";
    license = lib.licenses.mit;
    mainProgram = "llama-server";
    platforms = lib.platforms.linux;
    maintainers = [];
  };
})
