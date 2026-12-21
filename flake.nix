{
  description = "Exousia: C3 + libghostty-vt + SDL3 GPU terminal";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
    ghostty.url = "github:ghostty-org/ghostty/vt-1.1.0";
  };

  outputs =
    { nixpkgs, ghostty, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      ghosttyVt = ghostty.packages.${system}.libghostty-vt;
      c3ls = pkgs.stdenvNoCC.mkDerivation {
        pname = "c3ls";
        version = "1.4.17";
        src = pkgs.fetchurl {
          url = "https://github.com/c3lang/c3ls/releases/download/v1.4.17/c3ls-linux-x86_64.tar.gz";
          hash = "sha256-WZid6A3flKx+nNv28/ioKY1Qmcvysu1/La2sWHaBbYM=";
        };
        sourceRoot = ".";
        installPhase = ''
          install -Dm755 c3ls "$out/bin/c3ls"
        '';
      };
      runtimeLibPath = pkgs.lib.makeLibraryPath [
        ghosttyVt
        pkgs.sdl3
        pkgs.sdl3-ttf
        pkgs.vulkan-loader
      ];
      formatPackages = [
        pkgs.treefmt
        c3ls
        pkgs.nixfmt
        pkgs.clang-tools
        pkgs.shfmt
        pkgs.shellcheck
      ];
    in
    {
      formatter.${system} = pkgs.writeShellApplication {
        name = "exousia-fmt";
        runtimeInputs = formatPackages;
        text = ''
          exec treefmt "$@"
        '';
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.c3c
          ghosttyVt
          ghosttyVt.dev
          pkgs.sdl3
          pkgs.sdl3.dev
          pkgs.sdl3-ttf
          pkgs.shaderc
          pkgs.vulkan-loader
          pkgs.pkg-config
          pkgs.stdenv.cc
          pkgs.lefthook
        ]
        ++ formatPackages;

        # c3c invokes the system C linker, which finds libraries through
        # LIBRARY_PATH; the loader finds the shared libraries via LD_LIBRARY_PATH.
        LD_LIBRARY_PATH = runtimeLibPath;
        LIBRARY_PATH = runtimeLibPath;

        shellHook = ''
          echo "exousia: $(c3c --version | head -1); libghostty-vt ${ghosttyVt.version}; sdl3 ${pkgs.sdl3.version}; sdl3_ttf ${pkgs.sdl3-ttf.version}; c3ls ${c3ls.version}"
        '';
      };
    };
}
