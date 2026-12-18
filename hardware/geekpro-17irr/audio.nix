# JACK clients on the desktop go through PipeWire. Kept out of hardware/common
# so the laptop profile's audio stack does not change.
_: {
  services.pulseaudio.enable = false;
  services.pipewire.jack.enable = true;
}
