{ pkgs, ... }: {
  programs.nushell.commandCompletions.typst.nuScripts = "use";

  home.packages = with pkgs; [
    typst
  ];
}
