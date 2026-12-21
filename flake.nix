{
  description = "Exousia v0: C3 + libghostty-vt + Raylib terminal spike";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
    ghostty.url = "github:ghostty-org/ghostty/vt-1.1.0";
  };

  outputs = { nixpkgs, ghostty, ... }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      ghosttyVt = ghostty.packages.${system}.libghostty-vt;
      runtimeLibPath = pkgs.lib.makeLibraryPath [ ghosttyVt pkgs.raylib ];
    in {
      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.c3c
          ghosttyVt
          ghosttyVt.dev
          pkgs.raylib
          pkgs.pkg-config
          pkgs.stdenv.cc
        ];

        # c3c invokes the system C linker, which finds libraries through
        # LIBRARY_PATH; the loader finds the shared libraries via LD_LIBRARY_PATH.
        LD_LIBRARY_PATH = runtimeLibPath;
        LIBRARY_PATH = runtimeLibPath;

        shellHook = ''
          echo "exousia: $(c3c --version | head -1); libghostty-vt ${ghosttyVt.version}; raylib ${pkgs.raylib.version}"
        '';
      };
    };
}
