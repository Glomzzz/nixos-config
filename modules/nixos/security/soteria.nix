_: {
  # Soteria is the polkit authentication agent for the niri session. Something
  # has to answer polkit prompts or every privileged action (mounting a disk
  # through udiskie, asusd settings) fails silently with no dialog.
  security.soteria.enable = true;
}
