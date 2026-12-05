{
  lib,
  stdenv,
  coreutils,
  writeTextFile,
  nushell,
  python3,
  gtk4,
  glib,
  gobject-introspection-unwrapped,
  graphene,
  harfbuzz,
  pango,
  gdk-pixbuf,
}: let
  python = python3.withPackages (p: [p.pygobject3]);
  typelibs = lib.makeSearchPath "lib/girepository-1.0" (map lib.getLib [
    gtk4 glib gobject-introspection-unwrapped graphene harfbuzz pango gdk-pixbuf
  ]);
  mkNuDerivation = import ../../lib/mk-nu-derivation.nix {
    inherit lib nushell;
    system = stdenv.hostPlatform.system;
  };
  launcher = writeTextFile {
    name = "motion-gtk-launcher";
    executable = true;
    text = ''
      #!${nushell}/bin/nu --no-config-file
      $env.GDK_BACKEND = "wayland"
      $env.GI_TYPELIB_PATH = "${typelibs}"
      $env.PYTHONDONTWRITEBYTECODE = "1"
      ^${python}/bin/python3 ${./gtk_fixture.py}
    '';
  };
in
  mkNuDerivation {
    name = "motion-gtk-fixture";
    path = [coreutils];
    script = ''
      mkdir $"($env.out)/bin" $"($env.out)/share/motion-fixture"
      cp ${./gtk_fixture.py} $"($env.out)/share/motion-fixture/gtk_fixture.py"
      cp ${./test_gtk.py} $"($env.out)/share/motion-fixture/test_gtk.py"
      $env.GI_TYPELIB_PATH = "${typelibs}"
      $env.PYTHONDONTWRITEBYTECODE = "1"
      ^${python}/bin/python3 $"($env.out)/share/motion-fixture/test_gtk.py"
      ^install -m 0755 ${launcher} $"($env.out)/bin/motion-gtk-fixture"
    '';
  }
