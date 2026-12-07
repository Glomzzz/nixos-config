# Fresh (`fresh`): a pure-terminal editor with VS Code-style keys and no modes. Installed next to
# Emacs; Emacs stays the default editor.
{pkgs, ...}: {
  home.packages = [pkgs.fresh];
}
