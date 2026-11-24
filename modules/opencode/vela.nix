{
  stdenv,
  fetchurl,
  autoPatchelfHook,
  glibc,
}: stdenv.mkDerivation (finalAttrs: {
  pname = "vela";
  version = "0.1.9";
  # Powerformer's Linux CLI, as pinned by OpenDesign's pnpm-lock.yaml.
  src = fetchurl {
    url = "https://registry.npmjs.org/@powerformer/vela-cli-linux-x64/-/vela-cli-linux-x64-${finalAttrs.version}.tgz";
    hash = "sha512-9wOeeVNlEGVahdUaJyqCJtcArCwPEHNjIg+nhHmABQ5v6YXGaaF/nBO9FZMQeQipxpjxz4BGZvA+GAXfNf06zg==";
  };
  nativeBuildInputs = [autoPatchelfHook];
  buildInputs = [glibc];
  dontUnpack = true;
  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;
  installPhase = ''
    runHook preInstall
    tar -xzf "$src" package/bin/vela
    install -Dm755 package/bin/vela "$out/bin/vela"
    runHook postInstall
  '';
  meta = {
    description = "Official OpenDesign Vela CLI (login and quota queries)";
    homepage = "https://open-design.ai/";
    platforms = ["x86_64-linux"];
    mainProgram = "vela";
  };
})
