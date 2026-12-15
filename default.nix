{
  pkgs ? import <nixpkgs> { },
}:
{
  lib = import ./lib { inherit pkgs; };
  nixosModules = import ./nixos-modules;
  overlays = import ./overlays;
  univpn = pkgs.callPackage ./pkgs/univpn {
    zipFile = ./pkgs/univpn/univpn-linux-64-10781.19.0.1214.zip;
  };
  sunloginclient = pkgs.callPackage ./pkgs/sunloginclient { };
  velotype = pkgs.callPackage ./pkgs/velotype { };
  goose-desktop = pkgs.callPackage ./pkgs/goose-desktop { };
  syncclipboard = pkgs.callPackage ./pkgs/syncclipboard { };
}
