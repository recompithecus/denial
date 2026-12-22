# Settings built from a nutus checkout, for the UI sheet's stills:
#   nix build --impure -f tools/ui-sheet/settings.nix --arg nutusPath /path/to/nutus
# Denial's own expression, with the apps' source swapped in. Its tests are
# nutus' own business, so they do not run here.
{
  denialFlake ? builtins.getFlake (toString ../..),
  nutusPath,
}:
let
  pkgs = denialFlake.inputs.nixpkgs.legacyPackages.x86_64-linux;
  nutus = builtins.path {
    path = nutusPath;
    name = "nutus";
    filter = path: _: !(builtins.elem (baseNameOf path) [ ".git" "target" ]);
  };
  settings = pkgs.callPackage ../../nix/settings.nix {
    denialAppsSrc = nutus;
    gpuiSrc = denialFlake.inputs.gpui;
  };
in
settings.overrideAttrs (_: {
  doCheck = false;
})
