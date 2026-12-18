{ lib, pkgs, ... }:
let
  # The greeter's wallpaper is the desktop's planet picture without its bottom edge:
  # the original carries an "Artist Interpretation" caption there, which would sit on the
  # login screen. The picture is 2000x1166; its caption starts below row 1090.
  greeterWallpaper =
    pkgs.runCommand "greeter-wallpaper.jpg" { nativeBuildInputs = [ pkgs.imagemagick ]; }
      ''
        magick ${../../../assets/e022.jpg} -crop 2000x1085+0+0 +repage -quality 95 $out
      '';

  # sddm-astronaut in the system's Catppuccin Mocha colours over the space wallpaper.
  # The form is a frosted-glass column on the left: PartialBlur blurs the wallpaper
  # behind it (the red star becomes a soft glow) and FormBackgroundColor tints it.
  #
  # Values are quoted as the theme's own config files do. Unquoted, the INI reader
  # splits "Welcome back, Glom" at the comma into a list and the header disappears.
  #
  # The panel is 2560x1600 and niri shows it at scale 1.5, so the greeter runs at the
  # same scale (GreeterEnvironment below) and the theme canvas is the logical size.
  themeConfig = lib.mapAttrs (_: value: ''"${value}"'') {
    ScreenWidth = "1707";
    ScreenHeight = "1067";
    Font = "Noto Sans CJK SC";
    FontSize = "15";
    RoundCorners = "20";
    HeaderText = "Welcome back, Glom";
    Background = "Backgrounds/greeter-wallpaper.jpg";
    CropBackground = "true";
    DimBackground = "0.0";
    PartialBlur = "true";
    HaveFormBackground = "true";
    FormPosition = "left";

    HeaderTextColor = "#b4befe";
    DateTextColor = "#a6adc8";
    TimeTextColor = "#e6ecff";
    FormBackgroundColor = "#0b0d17";
    BackgroundColor = "#0b0d17";
    DimBackgroundColor = "#05060d";
    LoginFieldBackgroundColor = "#cc11111b";
    PasswordFieldBackgroundColor = "#cc11111b";
    LoginFieldTextColor = "#cdd6f4";
    PasswordFieldTextColor = "#cdd6f4";
    UserIconColor = "#89b4fa";
    PasswordIconColor = "#89b4fa";
    PlaceholderTextColor = "#a6adc8";
    WarningColor = "#f9e2af";
    LoginButtonTextColor = "#11111b";
    LoginButtonBackgroundColor = "#89b4fa";
    SystemButtonsIconsColor = "#cdd6f4";
    SessionButtonTextColor = "#cdd6f4";
    VirtualKeyboardButtonTextColor = "#cdd6f4";
    DropdownTextColor = "#cdd6f4";
    DropdownSelectedBackgroundColor = "#313244";
    DropdownBackgroundColor = "#11111b";
    HighlightTextColor = "#11111b";
    HighlightBackgroundColor = "#89b4fa";
    HighlightBorderColor = "#89b4fa";
    HoverUserIconColor = "#b4befe";
    HoverPasswordIconColor = "#b4befe";
    HoverSystemButtonsIconsColor = "#b4befe";
    HoverSessionButtonTextColor = "#b4befe";
    HoverVirtualKeyboardButtonTextColor = "#b4befe";
  };

  sddmTheme =
    (pkgs.sddm-astronaut.override {
      embeddedTheme = "astronaut";
      inherit themeConfig;
    }).overrideAttrs
      (old: {
        installPhase = (old.installPhase or "") + ''
          chmod u+w $out/share/sddm/themes/sddm-astronaut-theme/Backgrounds
          cp ${greeterWallpaper} $out/share/sddm/themes/sddm-astronaut-theme/Backgrounds/greeter-wallpaper.jpg
        '';
      });
in
{
  # SDDM owns tty1; other VTs remain password-based recovery consoles. SDDM's PAM
  # stack includes login, which passes the password to GNOME Keyring.
  security.pam.services.login = {
    allowNullPassword = lib.mkForce false;
    enableGnomeKeyring = true;
  };

  # SDDM runs its greeter on Wayland under Weston kiosk, matching the Wayland desktop
  # without enabling an X server. Niri remains the default session.
  services.displayManager.sddm = {
    enable = true;
    theme = "sddm-astronaut-theme";
    wayland.enable = true;
    wayland.compositor = "weston";
    extraPackages = [ pkgs.kdePackages.qtmultimedia ];
    # Weston shows the panel at scale 1, which would make the greeter's text small on
    # a 2560x1600 screen; scale it by the same 1.5 as niri.
    settings.General.GreeterEnvironment = "QT_SCALE_FACTOR=1.5";
  };

  environment.systemPackages = [ sddmTheme ];
}
