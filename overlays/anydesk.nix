# patchelf 0.19 corrupts this non-PIE binary (linked at 0x400000) when one
# run both replaces the interpreter and grows RUNPATH: the writable segment
# it creates overlaps the read-only first PT_LOAD, so ld.so segfaults in
# dl_main at startup. Setting RUNPATH first keeps the segments disjoint.
_: prev: {
  anydesk = prev.anydesk.overrideAttrs (oldAttrs: {
    postFixup = ''
      patchelf --set-rpath "${prev.lib.makeLibraryPath oldAttrs.buildInputs}" $out/bin/anydesk
      patchelf --set-interpreter "$(cat $NIX_CC/nix-support/dynamic-linker)" $out/bin/anydesk

      wrapProgram $out/bin/anydesk \
        --prefix PATH : ${
          prev.lib.makeBinPath [
            prev.lsb-release
            prev.pciutils
          ]
        } \
        --prefix GDK_BACKEND : x11 \
        --suffix PATH : ${prev.lib.makeBinPath [ prev.net-tools ]} \
        --set GTK_THEME Adwaita
    '';
  });
}
