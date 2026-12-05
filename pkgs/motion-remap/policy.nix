{ pkgs, gtkBoundaries ? false, gtkFullTrial ? false }:
let
  inherit (pkgs) lib;
  defaultPolicy = builtins.fromTOML (builtins.readFile ../../dotfiles/motion/remap.toml);
  toml = pkgs.formats.toml {};
  rawPolicy = toml.generate "motion-remap.toml" (lib.recursiveUpdate defaultPolicy {
    pass.terminal_exes = defaultPolicy.pass.terminal_exes ++ ["${pkgs.nushell}/bin/nu"];
    # Leave terminal selectors absent until the dedicated binary and Kitty mode are certified.
    profiles.gtk-motion-fixture =
      lib.optionalAttrs (gtkBoundaries || gtkFullTrial) { enabled = true; }
      // lib.optionalAttrs (gtkBoundaries && !gtkFullTrial) {
        actions = ["line-start" "line-end" "buffer-start" "buffer-end"];
      };
  });
  keys = ../../dotfiles/motion/keys.json;
in pkgs.runCommand "motion-remap-policy" {} ''
  mkdir -p "$out"
  ${pkgs.motion-remap}/bin/motion-remap compile --keys ${keys} --policy ${rawPolicy} > "$out/profiles.json"
  cp ${keys} "$out/keys.json"
  cp ${rawPolicy} "$out/remap.toml"
''
