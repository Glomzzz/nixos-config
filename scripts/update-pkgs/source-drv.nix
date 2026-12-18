# The store derivation of a package's source, for nix-store --realise. It is empty when the source is a path or a
# string, which needs no build. UPDATE_REPO names the repository and UPDATE_PKG the package, as in default.nix.
{
  repo ? builtins.getEnv "UPDATE_REPO",
}:
let
  pkg = builtins.getEnv "UPDATE_PKG";
  attrs = import ./default.nix { inherit repo; };
  package = attrs.${pkg} or (throw "update-pkgs: ${pkg} is not a package of ${repo}");
  src = package.src or null;
in
if src != null && builtins.isAttrs src && src ? drvPath then src.drvPath else ""
