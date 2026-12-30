# Quickshell weather helper: current temperature and WMO weather code from Open-Meteo.
# Prints one JSON line. Any failure prints the fallback line, so the shell degrades in place.

# Prints the fallback line and exits 0, so the shell keeps the widget and shows it as unavailable.
def fallback [] {
    print '{"text":"","tooltip":"weather unavailable","class":"unavailable"}'
    exit 0
}

# WMO 4677 present-weather codes, as documented by Open-Meteo. Glyphs are material-design icons from
# JetBrainsMono Nerd Font, each confirmed by NAME in the font's cmap rather than by guessing a codepoint.
# The default arm matters: an unmapped code must still render a glyph plus the number, so a gap is
# visible and diagnosable instead of showing a blank widget.
def wmo [code: int] {
    match $code {
        0 => { icon: "\u{F0599}", desc: "Clear sky" }
        1 => { icon: "\u{F0595}", desc: "Mainly clear" }
        2 => { icon: "\u{F0595}", desc: "Partly cloudy" }
        3 => { icon: "\u{F0590}", desc: "Overcast" }
        45 => { icon: "\u{F0591}", desc: "Fog" }
        48 => { icon: "\u{F0591}", desc: "Depositing rime fog" }
        51 => { icon: "\u{F0F33}", desc: "Light drizzle" }
        53 => { icon: "\u{F0F33}", desc: "Moderate drizzle" }
        55 => { icon: "\u{F0F33}", desc: "Dense drizzle" }
        56 => { icon: "\u{F067F}", desc: "Light freezing drizzle" }
        57 => { icon: "\u{F067F}", desc: "Dense freezing drizzle" }
        61 => { icon: "\u{F0597}", desc: "Slight rain" }
        63 => { icon: "\u{F0597}", desc: "Moderate rain" }
        65 => { icon: "\u{F0596}", desc: "Heavy rain" }
        66 => { icon: "\u{F067F}", desc: "Light freezing rain" }
        67 => { icon: "\u{F067F}", desc: "Heavy freezing rain" }
        71 => { icon: "\u{F0598}", desc: "Slight snowfall" }
        73 => { icon: "\u{F0598}", desc: "Moderate snowfall" }
        75 => { icon: "\u{F0598}", desc: "Heavy snowfall" }
        77 => { icon: "\u{F0598}", desc: "Snow grains" }
        80 => { icon: "\u{F0597}", desc: "Slight rain showers" }
        81 => { icon: "\u{F0597}", desc: "Moderate rain showers" }
        82 => { icon: "\u{F0596}", desc: "Violent rain showers" }
        85 => { icon: "\u{F0598}", desc: "Slight snow showers" }
        86 => { icon: "\u{F0598}", desc: "Heavy snow showers" }
        95 => { icon: "\u{F0593}", desc: "Thunderstorm" }
        96 => { icon: "\u{F0592}", desc: "Thunderstorm with slight hail" }
        99 => { icon: "\u{F0592}", desc: "Thunderstorm with heavy hail" }
        _ => { icon: "\u{F0F2F}", desc: $"Unmapped WMO code ($code)" }
    }
}

def main [] {
    let url = 'https://api.open-meteo.com/v1/forecast?latitude=3.139&longitude=101.6869&current=temperature_2m,weather_code&timezone=Asia%2FSingapore'
    let fetch = (^curl --max-time 10 --retry 2 --silent --fail --show-error $url | complete)
    if $fetch.stderr != "" { print -e ($fetch.stderr | str trim) }
    if $fetch.exit_code != 0 { fallback }
    if ($fetch.stdout | str trim) == "" { fallback }

    let parsed = (try { $fetch.stdout | from json } catch { fallback })
    let current = ($parsed | get -o current)
    if (($current | describe) | str starts-with "record") == false { fallback }

    # The three fields share one failure path, and time is checked with them: it is printed in
    # the tooltip, so a null or empty value would render as "Updated null".
    let temp = ($current | get -o temperature_2m)
    let code = ($current | get -o weather_code)
    let observed = ($current | get -o time)
    let numeric = ["int", "float"]
    if ((($temp | describe) in $numeric) == false) or ((($code | describe) in $numeric) == false) { fallback }
    if (($observed | describe) != "string") or (($observed | str length) == 0) { fallback }

    let temp_c = ($temp | math round | into int | into string)
    let code_i = ($code | into int)
    let w = (wmo $code_i)
    {
        text: $"($w.icon) ($temp_c)°C",
        tooltip: ([
            $"Kuala Lumpur: ($w.desc)",
            (($temp_c) + "°C  (WMO " + ($code_i | into string) + ")"),
            $"Updated ($observed)"
        ] | str join "\n"),
        class: "weather"
    } | to json -r | print
}
