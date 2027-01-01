#!/bin/bash
#
# kde-wal.sh - build a pywal color scheme from the active KDE Plasma wallpaper
#              and publish it as Zed themes ("Pywal" and "Pywal Light").
#
# Usage: ./kde-wal.sh [-q]
#   -q   quiet: only warnings and errors are printed

set -uo pipefail

CONFIG_FILE="$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc"
WAL_CACHE="$HOME/.cache/wal"
ZED_SOURCE="$WAL_CACHE/zed-pywal.json"
ZED_DIR="$HOME/.config/zed/themes"
ZED_THEME="$ZED_DIR/pywal.json"
ZED_LIGHT_TEMPLATE="$HOME/.config/wal/templates/zed-pywal-light.json"
ZED_LIGHT_SOURCE="$WAL_CACHE/zed-pywal-light.json"
ZED_LIGHT_THEME="$ZED_DIR/pywal-light.json"

QUIET=0
[[ "${1:-}" == "-q" ]] && QUIET=1

# All output goes to stderr so stdout stays free for pipelines.
if [[ -t 2 ]]; then
    C_INFO='\e[1;34m'; C_OK='\e[1;32m'; C_WARN='\e[1;33m'; C_ERR='\e[1;31m'; C_DIM='\e[2m'; C_OFF='\e[0m'
else
    C_INFO=''; C_OK=''; C_WARN=''; C_ERR=''; C_DIM=''; C_OFF=''
fi

info() { (( QUIET )) || printf '%b==>%b %s\n' "$C_INFO" "$C_OFF" "$*" >&2; }
ok()   { (( QUIET )) || printf '%b==>%b %s\n' "$C_OK"   "$C_OFF" "$*" >&2; }
warn() { printf '%b warning:%b %s\n' "$C_WARN" "$C_OFF" "$*" >&2; }
err()  { printf '%b error:%b %s\n'   "$C_ERR"  "$C_OFF" "$*" >&2; }
dim()  { (( QUIET )) || printf '%b    %s%b\n' "$C_DIM" "$*" "$C_OFF" >&2; }

fail() { err "$*"; exit 1; }

# --- preconditions -----------------------------------------------------------

trap 'err "interrupted"; exit 130' INT TERM

info "KDE wallpaper -> pywal -> Zed theme"

command -v wal >/dev/null 2>&1 || fail "'wal' (pywal) not found in PATH"
[[ -r "$CONFIG_FILE" ]] || fail "Plasma config not readable: $CONFIG_FILE"

dim "config: $CONFIG_FILE"

# --- locate the wallpaper ----------------------------------------------------

# Every configured wallpaper (one per activity/containment), newest first.
mapfile -t WALLPAPER_LINES < <(grep -E '^Image=file://' "$CONFIG_FILE" 2>/dev/null)

if (( ${#WALLPAPER_LINES[@]} == 0 )); then
    fail "no 'Image=file://...' entry in Plasma config (is a wallpaper set?)"
fi
dim "wallpaper entries in config: ${#WALLPAPER_LINES[@]}"

# Resolve one entry to a usable image file: the entry itself, or the largest
# image inside it when the value points at a slideshow directory.
resolve_wallpaper() {
    local path="${1#*file://}"
    path="${path%\"}"

    if [[ -f "$path" && -r "$path" ]]; then
        printf '%s' "$path"
        return 0
    fi

    if [[ -d "$path" ]]; then
        info "slideshow directory, picking its largest image"
        dim "dir: $path"
        local found count
        found=$(find "$path" -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.bmp' -o -iname '*.webp' \) \
            -printf '%s\t%p\n' 2>/dev/null | sort -rn | head -1 | cut -f2-)
        count=$(find "$path" -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.bmp' -o -iname '*.webp' \) \
            2>/dev/null | wc -l)
        if [[ -n "$found" ]]; then
            dim "candidates: $count"
            printf '%s' "$found"
            return 0
        fi
        warn "no image files inside $path"
        return 1
    fi

    warn "wallpaper path missing or unreadable: $path"
    return 1
}

WALLPAPER=''
USED_ENTRY=0
for line in "${WALLPAPER_LINES[@]}"; do
    (( USED_ENTRY++ ))
    if WALLPAPER=$(resolve_wallpaper "$line") && [[ -n "$WALLPAPER" ]]; then
        (( ${#WALLPAPER_LINES[@]} > 1 )) && dim "using entry $USED_ENTRY of ${#WALLPAPER_LINES[@]}"
        break
    fi
    WALLPAPER=''
done

[[ -n "$WALLPAPER" ]] || fail "no usable wallpaper image found in Plasma config"

WALL_SIZE=$(du -h "$WALLPAPER" 2>/dev/null | cut -f1)
WALL_DIMS=$(identify -format '%wx%h' "$WALLPAPER" 2>/dev/null || echo '?')
info "wallpaper: $WALLPAPER"
dim "size: $WALL_SIZE, dimensions: $WALL_DIMS"

# --- generate the palette ----------------------------------------------------

info "extracting colors with pywal"
START=$(date +%s%N)

if ! WAL_OUTPUT=$(wal -q -i "$WALLPAPER" 2>&1); then
    [[ -n "$WAL_OUTPUT" ]] && dim "$WAL_OUTPUT"
    fail "wal failed for $WALLPAPER"
fi
# pywal leaks ImageMagick's deprecation notice; it is not our problem.
WAL_OUTPUT=$(grep -v -e 'convert command is deprecated' <<<"$WAL_OUTPUT" | grep -v '^$')
[[ -n "$WAL_OUTPUT" ]] && dim "$WAL_OUTPUT"

ELAPSED=$(( ( $(date +%s%N) - START ) / 1000000 ))
[[ -f "$WAL_CACHE/colors.json" ]] || fail "pywal produced no $WAL_CACHE/colors.json"
ok "palette written to $WAL_CACHE ($ELAPSED ms)"
dim "$(jq -r '"background #\(.special.background|sub("#";"")) / foreground #\(.special.foreground|sub("#";"")), \(.colors|length) colors"' "$WAL_CACHE/colors.json" 2>/dev/null || echo 'palette details unavailable (jq missing?)')"

# The interpreter wal itself runs on, so that its modules can be imported.
WAL_PYTHON=$(sed -n '1s/^#! *//p' "$(command -v wal)")
WAL_PYTHON=${WAL_PYTHON:-python3}

# Zed paints a list row and its 1px border in the same color, so a translucent
# one doubles up along the edges and shows as lines between the rows. Replace
# those colors in a rendered theme with the solid color they give on top of the
# theme's background.
solidify_lists() {
    $WAL_PYTHON - "$1" <<'PY'
import re
import sys

from pywal import util

KEYS = {
    "panel.background",
    "element.hover", "element.active", "element.selected",
    "ghost_element.hover", "ghost_element.active", "ghost_element.selected",
}

path = sys.argv[1]
with open(path) as file:
    theme = file.read()
background = util.hex_to_rgb(re.search(r'"background": "(#[0-9a-fA-F]{6})', theme)[1])


def solid(match):
    key, color, alpha = match.groups()
    if key not in KEYS:
        return match[0]
    alpha = int(alpha, 16) / 255
    mixed = [round(c * alpha + b * (1 - alpha))
             for c, b in zip(util.hex_to_rgb(color), background)]
    return '"%s": "%s"' % (key, util.rgb_to_hex(mixed))


theme = re.sub(r'"([\w.]+)": "(#[0-9a-fA-F]{6})([0-9a-fA-F]{2})"', solid, theme)
with open(path, "w") as file:
    file.write(theme)
PY
}

# --- render the light Zed theme ----------------------------------------------

# 'wal -i' above fills every template with the dark palette, so the light one is
# rendered separately. Going through pywal's own modules instead of 'wal -l'
# leaves terminals, wallpaper and the rest of the cache on the dark palette.
# pywal's light accents are too pale to read on a light background; they are
# darkened until they reach a readable contrast.
render_light() {
    $WAL_PYTHON - "$WALLPAPER" "$ZED_LIGHT_TEMPLATE" "$ZED_LIGHT_SOURCE" <<'PY'
import colorsys
import sys

from pywal import colors, export, util

ACCENT_CONTRAST = 5.0
TEXT_CONTRAST = 9.0
MIN_SATURATION = 0.35


def luminance(color):
    rgb = [c / 255 for c in util.hex_to_rgb(color)]
    r, g, b = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    low, high = sorted((luminance(a), luminance(b)))
    return (high + 0.05) / (low + 0.05)


def readable(color, background, target, min_saturation=0.0):
    """Darken a color, keeping its hue, until it stands out from background."""
    h, l, s = colorsys.rgb_to_hls(*[c / 255 for c in util.hex_to_rgb(color)])
    s = max(s, min_saturation)
    while True:
        rgb = colorsys.hls_to_rgb(h, max(l, 0), s)
        result = util.rgb_to_hex([round(c * 255) for c in rgb])
        if l <= 0 or contrast(result, background) >= target:
            return result
        l -= 0.01


image, template, output = sys.argv[1:]
palette = colors.get(image, light=True)
special, ansi = palette["special"], palette["colors"]
background = special["background"]

for i in range(1, 16):
    key = "color%d" % i
    if i in (7, 15):
        ansi[key] = readable(ansi[key], background, TEXT_CONTRAST)
    elif i == 8:
        ansi[key] = readable(ansi[key], background, ACCENT_CONTRAST)
    else:
        ansi[key] = readable(ansi[key], background, ACCENT_CONTRAST, MIN_SATURATION)
special["foreground"] = special["cursor"] = ansi["color15"]

export.template(export.flatten_colors(palette), template, output)
PY
}

LIGHT_READY=0
if [[ ! -f "$ZED_LIGHT_TEMPLATE" ]]; then
    warn "$ZED_LIGHT_TEMPLATE missing, skipping light Zed theme"
else
    info "rendering light Zed theme"
    if LIGHT_OUTPUT=$(render_light 2>&1 && solidify_lists "$ZED_LIGHT_SOURCE" 2>&1); then
        LIGHT_READY=1
    else
        warn "light palette failed, keeping the previous light Zed theme"
        dim "$LIGHT_OUTPUT"
    fi
fi

# --- publish to Zed ----------------------------------------------------------

info "publishing Zed theme"
mkdir -p "$ZED_DIR" || fail "cannot create $ZED_DIR"

if [[ ! -f "$ZED_SOURCE" ]]; then
    warn "$ZED_SOURCE missing, skipping Zed theme update"
    dim "hint: install the pywal Zed template (pywal16/zed template)"
else
    if ! DARK_OUTPUT=$(solidify_lists "$ZED_SOURCE" 2>&1); then
        warn "could not make list colors solid, file lists may show lines"
        dim "$DARK_OUTPUT"
    fi
    if cp "$ZED_SOURCE" "$ZED_THEME"; then
        ok "Zed theme: $ZED_THEME ($(du -h "$ZED_THEME" | cut -f1))"
    else
        fail "cannot copy $ZED_SOURCE -> $ZED_THEME"
    fi
fi

if (( LIGHT_READY )); then
    if cp "$ZED_LIGHT_SOURCE" "$ZED_LIGHT_THEME"; then
        ok "Zed light theme: $ZED_LIGHT_THEME ($(du -h "$ZED_LIGHT_THEME" | cut -f1))"
    else
        fail "cannot copy $ZED_LIGHT_SOURCE -> $ZED_LIGHT_THEME"
    fi
fi

ok "done"
exit 0
