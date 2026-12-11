{
  description = "Official Go SDK for Yily, a self-hosted secret management server.";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = import nixpkgs { inherit system; };

        name = "yily-sdk-go";

        # Tools needed to lint, test and build the SDK.
        # `stdenv` already provides the C compiler required by `go test -race` (CGO).
        checkPkgs = with pkgs; [
          go
          golangci-lint
          just
        ];

        # Tools available in `nix develop`.
        devPkgs = checkPkgs ++ [ pkgs.nixfmt ];
      in
      {
        # `nix develop` provides the Go toolchain and the linting tools.
        devShells.default = pkgs.mkShell {
          buildInputs = devPkgs;
          shellHook = ''
            unset GOROOT
            echo "welcome to the ${name} dev shell!"
          '';
        };

        # `nix fmt` formats every Nix file (nixfmt via treefmt).
        formatter = pkgs.nixfmt-tree;

        # `nix flake check` runs the same commands as CI, through the justfile.
        checks.default = pkgs.stdenv.mkDerivation {
          pname = "${name}-checks";
          version = "0.0.0";
          src = ./.;
          nativeBuildInputs = checkPkgs;

          buildPhase = ''
            runHook preBuild

            # Keep caches inside the writable build directory.
            export HOME=$TMPDIR
            export GOCACHE=$TMPDIR/go-cache
            export GOLANGCI_LINT_CACHE=$TMPDIR/golangci-lint

            just check

            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall

            mkdir -p $out
            if [ -d coverage ]; then
              cp -r coverage $out/
            fi

            runHook postInstall
          '';
        };
      }
    );
}
