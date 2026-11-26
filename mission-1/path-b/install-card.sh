#!/usr/bin/env bash
# MISSION 1 — Path B: SD-card gpauto autoexec.
#
# Prepares a card that roots the camera with no network trigger: the standard
# dropbear payload PLUS a `gpauto` file that gpNet runs at boot / SD-insert /
# factory-reset. The gpauto lines clear the production gate and fire SC as two
# back-to-back LOCAL commands, so there is no network suspend/ordering race.
#
#   ./mission-1/path-b/install-card.sh /media/$USER/<CARD>
#   ./mission-1/path-b/install-card.sh /media/$USER/<CARD> --pubkey ~/.ssh/id_ed25519.pub
#   ./mission-1/path-b/install-card.sh /media/$USER/<CARD> --key-only --pubkey ~/.ssh/id_ed25519.pub
#   ./mission-1/path-b/install-card.sh /media/$USER/<CARD> --passphrase <camera-wifi-pass>
#   SC_REPEAT=5 ./mission-1/path-b/install-card.sh /media/$USER/<CARD>
#
# All options except --passphrase / --sc-repeat are passed straight to
# scripts/install-card.sh (so --pubkey / --password / --key-only work as usual).
#
# gpauto format (what gets written to the card root):
#   <passphrase>            line 1: the camera's app/Wi-Fi passphrase (default below).
#                           Validated by gpNet unless it runs via the factory-reset
#                           / default-config path, which bypasses the check.
#   SU%9c%01%00%00%00%00    -> gpsend SU... -> BPsetSU -> clears STS_CSI_PRODUCTION_BUILD
#   SC%02 (x N)             -> gpsend SC%02 -> RTsetSC (un-gated) -> root. Repeated to
#                              beat the launch-ordering of the two backgrounded gpsends.
set -euo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
INSTALL="$ROOT/scripts/install-card.sh"
[ -x "$INSTALL" ] || { echo "error: $INSTALL not found/executable" >&2; exit 2; }

# Default is the stock app passphrase baked into initDefaultConfig; override with
# --passphrase if your camera uses a custom Wi-Fi password.
PASSPHRASE="${PASSPHRASE:-goprohero}"
SC_REPEAT="${SC_REPEAT:-3}"

MP=""
PASSTHRU=()
while [ $# -gt 0 ]; do
    case "$1" in
        --passphrase)
            [ $# -ge 2 ] || { echo "error: --passphrase needs a value" >&2; exit 2; }
            PASSPHRASE="$2"; shift ;;
        --sc-repeat)
            [ $# -ge 2 ] || { echo "error: --sc-repeat needs a value" >&2; exit 2; }
            SC_REPEAT="$2"; shift ;;
        -h|--help) sed -n '2,30p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
        --pubkey|--password) PASSTHRU+=("$1"); if [ $# -ge 2 ]; then case "$2" in --*) ;; *) PASSTHRU+=("$2"); shift ;; esac; fi ;;
        --key-only) PASSTHRU+=("$1") ;;
        -*) echo "error: unknown option: $1" >&2; exit 2 ;;
        *)  MP="$1" ;;
    esac
    shift
done

[ -n "$MP" ] || { echo "error: give the card mount point" >&2; exit 2; }
[ -d "$MP" ] || { echo "error: $MP is not a directory" >&2; exit 2; }
case "$SC_REPEAT" in ''|*[!0-9]*) echo "error: --sc-repeat must be a number" >&2; exit 2 ;; esac
[ "$SC_REPEAT" -ge 1 ] || { echo "error: --sc-repeat must be >= 1" >&2; exit 2; }

# 1. stage the dropbear payload (reuses the standard installer + card checks)
echo "== staging dropbear payload via scripts/install-card.sh"
"$INSTALL" "$MP" "${PASSTHRU[@]+"${PASSTHRU[@]}"}"

# 2. write the gpauto autoexec
echo "== writing $MP/gpauto"
{
    printf '%s\n' "$PASSPHRASE"
    printf 'SU%%9c%%01%%00%%00%%00%%00\n'
    i=0; while [ "$i" -lt "$SC_REPEAT" ]; do printf 'SC%%02\n'; i=$((i + 1)); done
} > "$MP/gpauto"
chmod 644 "$MP/gpauto"
sync

echo
echo "gpauto written (passphrase line + SU + ${SC_REPEAT}x SC):"
sed 's/^/    /' "$MP/gpauto"
echo
echo "next:"
echo "  1. put the card in the camera"
echo "  2. attach USB (so you can log in afterward), then power the camera on"
echo "     (boot runs gpauto; or trigger it by re-inserting the card / factory reset)"
echo "  3. ssh root@172.23.148.51        # USB"
echo
echo "if the passphrase line is wrong for your unit, re-run with"
echo "  --passphrase <your camera's Wi-Fi password>   (or rely on the factory-reset path)"
