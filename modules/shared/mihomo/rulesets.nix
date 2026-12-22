{ pkgs }:
let
  # Seed copies of the MetaCubeX rule lists, pinned to one meta-rules-dat commit. The
  # NixOS module copies each one into the state directory when it is missing, so the
  # first start works offline. mihomo's rule-provider interval keeps them current.
  revision = "72a5474a02fc0877e3471fb9fe37c6c9ddc012cd";
  fetch =
    name: file: hash:
    pkgs.fetchurl {
      name = "${name}.list";
      url = "https://raw.githubusercontent.com/MetaCubeX/meta-rules-dat/${revision}/geo/${file}.list";
      inherit hash;
    };
in
{
  geosite-openai =
    fetch "geosite-openai" "geosite/openai"
      "sha256-f+GCyavBvcHmIUrpKiwzOu34BT73PCliUEouSzZAQGY=";
  geosite-anthropic =
    fetch "geosite-anthropic" "geosite/anthropic"
      "sha256-Me8iuFfaJc37QIC950pIX+1S7MxvwUMRGT+BGUWTjXg=";
  geosite-google-gemini =
    fetch "geosite-google-gemini" "geosite/google-gemini"
      "sha256-5ES4nMm325op1X1O/IyBwXIBeIR/9QYO3+U8bgKVjt8=";
  geosite-google =
    fetch "geosite-google" "geosite/google"
      "sha256-m7pxgoGBqj9ke9pfh4vf9Cxorjajc9znXRC8lPX298Q=";
  geosite-geolocation-not-cn =
    fetch "geosite-geolocation-not-cn" "geosite/geolocation-!cn"
      "sha256-BNh+7lNJ0KXpNA5jmxyF9Tc1MT4q8GzTYA2eBAIw+FI=";
  geosite-cn = fetch "geosite-cn" "geosite/cn" "sha256-cDxwb5Ja+nVqQEE2ziy+qFZ2OWnSQSgM5VNFUZ3JMy8=";
  geosite-steam =
    fetch "geosite-steam" "geosite/steam"
      "sha256-OdCQbu4r5QF3HSOZp4kOLyJJXZNfjmCLscPj8twJPBU=";
  geoip-hk = fetch "geoip-hk" "geoip/hk" "sha256-qpn6jSQIVMzSYECBWOWyPqTvMp90TGkDgoPfWz4IfR0=";
  geoip-mo = fetch "geoip-mo" "geoip/mo" "sha256-6ApTpRLD8f1n4VacTBW99hvYJtuzIxfSU1XehbKdnT8=";
  geoip-cn = fetch "geoip-cn" "geoip/cn" "sha256-p8tA1+MIK+9tM/jDuyA547IQwRm0VuOrC7GIecXVr1I=";
}
