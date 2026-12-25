{
  pkgs,
  lib,
  src,
  lockFile,
  outDir ? null,
  pname,
  version,
  nativeBuildInputs ? [ ],
  buildInputs ? [ ],
  registry ? "https://registry.npmjs.org",
  buildDependencies ? [ ],
  buildCommand ? null,
  runScripts ? true,
  ...
}@attrs:

pkgs.stdenv.mkDerivation (
  let
    parsedLockfile = import ./parse.nix {
      inherit lockFile;
      inherit pkgs;
    };
    patchedLockfile = import ./patch.nix {
      inherit pkgs;
      inherit lib;
      inherit registry;
      inherit buildDependencies;
      attrs = {
        inherit
          nativeBuildInputs
          buildInputs
          registry
          buildDependencies
          ;
      };

      lockFile = parsedLockfile;
    };
    patchedLockfileYaml = pkgs.writeText "pnpm-lock.yaml" (lib.toJSON patchedLockfile);
  in
  lib.recursiveUpdate
    {
      inherit
        src
        pname
        version
        nativeBuildInputs
        buildInputs
        ;

      strictDeps = true;

      env = {
        CI = "TRUE";
      };

      configurePhase = ''
        export HOME=$(mktemp -d)

        runHook preConfigure

        cp -fv ${patchedLockfileYaml} pnpm-lock.yaml

        store=$(pnpm --pm-on-fail=warn store path)
        mkdir -p $(dirname $store)

        pnpm config set minimumReleaseAge 0
        pnpm config set trustLockfile true
        pnpm config set blockExoticSubdeps false

        ${lib.optionalString runScripts "pnpm run --if-present preinstall"}

        echo "Installing"
        echo "pnpm executable: $(command -v pnpm)"
        pnpm --version
        pnpm install --help >/dev/null

        set -x
        pnpm install \
          --ignore-scripts \
          --frozen-lockfile \
          --offline \
          --pm-on-fail=warn \
          --fetch-retries=0
        set +x

        echo abc

        ${lib.optionalString runScripts "pnpm --pm-on-fail=warn run --if-present postinstall"}

        echo def

        runHook postConfigure
      '';

      buildPhase = ''
        runHook preBuild

        ${
          if buildCommand != null then
            "pnpm --pm-on-fail=warn run ${buildCommand}"
          else
            "
            pnpm --pm-on-fail=warn run --if-present prepare
            pnpm --pm-on-fail=warn run --if-present prebuild
            pnpm --pm-on-fail=warn run --if-present build
            pnpm --pm-on-fail=warn run --if-present prepublishOnly
          "
        }

        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall

        ${if outDir != null then "mv ${outDir} $out" else "mkdir $out; cp -r . $out"}

        runHook postInstall
      '';

    }
    (
      attrs
      // {
        pkgs = null;
        lib = null;
        lockFile = null;
        outDir = null;
        registry = null;
        buildDependencies = null;
        buildCommand = null;
        runScripts = null;
      }
    )
)
