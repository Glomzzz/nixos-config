.pragma library

var _rawCache = {};
var _uriCache = {};

function colorToHex(c) {
    if (!c || c.r === undefined)
        return "#ffffff";
    const r = Math.round(Math.max(0, Math.min(1, c.r)) * 255);
    const g = Math.round(Math.max(0, Math.min(1, c.g)) * 255);
    const b = Math.round(Math.max(0, Math.min(1, c.b)) * 255);
    const h = n => (n < 16 ? "0" : "") + n.toString(16);
    return "#" + h(r) + h(g) + h(b);
}

function getRaw(name) {
    return _rawCache[name];
}

function setRaw(name, raw) {
    _rawCache[name] = raw || "";
}

function getTintedUri(name, colorObj) {
    if (!name)
        return "";
    const hex = colorToHex(colorObj);
    const key = name + "|" + hex;
    if (_uriCache[key] !== undefined)
        return _uriCache[key];
    const raw = _rawCache[name];
    if (!raw)
        return "";
    const tinted = raw.replace(/(#ffffff|#fff|\bwhite\b|currentColor)/gi, hex);
    const uri = "data:image/svg+xml;utf8," + tinted
        .replace(/#/g, "%23")
        .replace(/\r?\n/g, " ");
    _uriCache[key] = uri;
    return uri;
}
