#!/usr/bin/env bash
#
# theme.sh - promjena starship teme
#
#   theme.sh              meni sa izborom
#   theme.sh <ime>        odmah postavi temu (npr. theme.sh neon)
#   theme.sh -l           lista tema (* = aktivna)
#   theme.sh -p [ime]     pregled jedne ili svih tema, bez promjene
#
# Teme su *.toml fajlovi u folderu ove skripte; "starship-" se u imenu izostavlja.

set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
TARGET="${XDG_CONFIG_HOME:-$HOME/.config}/starship.toml"

die() { printf 'Greška: %s\n' "$*" >&2; exit 1; }

shopt -s nullglob
FILES=("$DIR"/*.toml)
(( ${#FILES[@]} )) || die "nema tema u $DIR"

name_of() { local n; n="$(basename "$1" .toml)"; printf '%s' "${n#starship-}"; }

file_of() {
    local f
    for f in "${FILES[@]}"; do
        [[ "$(name_of "$f")" == "$1" ]] && { printf '%s' "$f"; return 0; }
    done
    return 1
}

is_active() { cmp -s "$1" "$TARGET"; }

list() {
    local f i=0 mark
    for f in "${FILES[@]}"; do
        i=$((i + 1)); mark=' '
        if is_active "$f"; then mark='*'; fi
        printf '%s %2d) %s\n' "$mark" "$i" "$(name_of "$f")"
    done
}

preview() {
    local cols; cols="$(tput cols 2>/dev/null || echo 100)"
    printf '\n── %s ──' "$(name_of "$1")"
    STARSHIP_CONFIG="$1" STARSHIP_SHELL='' starship prompt --terminal-width "$cols"
    printf '\n'
}

apply() {
    local f saved
    # Ako je aktivni config ručno mijenjan i nigdje sačuvan, prvo ga sačuvaj.
    if [[ -f "$TARGET" ]]; then
        saved=0
        for f in "${FILES[@]}"; do
            if is_active "$f"; then saved=1; break; fi
        done
        if (( ! saved )); then
            f="$DIR/nesacuvano-$(date +%Y%m%d-%H%M%S).toml"
            cp -- "$TARGET" "$f"
            printf 'Aktivni config nije bio među temama, sačuvan kao: %s\n' "$f"
        fi
    fi
    cp -- "$1" "$TARGET.tmp"
    mv -f -- "$TARGET.tmp" "$TARGET"
    printf 'Aktivna tema: %s\n' "$(name_of "$1")"
}

pick() {
    local choice
    list
    read -rp 'Broj ili ime teme (Enter = odustani): ' choice || { echo; return 0; }
    [[ -n "$choice" ]] || return 0
    if [[ "$choice" =~ ^[0-9]{1,4}$ ]]; then
        (( 10#$choice >= 1 && 10#$choice <= ${#FILES[@]} )) || die "nema teme pod brojem $choice"
        apply "${FILES[10#$choice - 1]}"
    else
        set_by_name "$choice"
    fi
}

set_by_name() {
    local f
    f="$(file_of "$1")" || die "nema teme '$1' (lista: $(basename "$0") -l)"
    apply "$f"
}

case "${1:-}" in
    '')           pick ;;
    -l|--list)    list ;;
    -h|--help)    sed -n '3,10s/^# \{0,1\}//p' "${BASH_SOURCE[0]}" ;;
    -p|--preview)
        if [[ -n "${2:-}" ]]; then
            f="$(file_of "$2")" || die "nema teme '$2'"
            preview "$f"
        else
            for f in "${FILES[@]}"; do preview "$f"; done
        fi ;;
    -*)           die "nepoznata opcija $1 (pomoć: -h)" ;;
    *)            set_by_name "$1" ;;
esac
