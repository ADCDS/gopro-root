# Path B — root MISSION 1 from the SD card (preferred)

No network trigger. The card carries the dropbear payload **plus** a `gpauto` file
that `gpNet` runs by itself (at boot, on SD-insert, or on factory-reset). The gpauto
lines clear the production gate and fire `SC` as two back-to-back **local** commands,
so Path A's network suspend/ordering race doesn't apply.

## Requirements

- MISSION 1 (04.01.00), an SD card, a card reader.
- Host tools: the same as `scripts/install-card.sh` (`qemu-aarch64`, `openssl`).
- USB cable to log in after the camera roots itself (Wi-Fi is off at boot).

## Use

```bash
# 1. prepare the card (dropbear payload + gpauto). Reuses scripts/install-card.sh.
./mission-1/path-b/install-card.sh /media/$USER/<CARD>
#    auth modes pass straight through:
./mission-1/path-b/install-card.sh /media/$USER/<CARD> --key-only --pubkey ~/.ssh/id_ed25519.pub
#    custom Wi-Fi password on your unit? set the gpauto first line:
./mission-1/path-b/install-card.sh /media/$USER/<CARD> --passphrase <camera-wifi-pass>

# 2. card into the camera, attach USB, power on. gpauto runs during boot.

# 3. log in
ssh root@172.23.148.51        # USB
```

## How it works

```
/tmp/fuse_d/gpauto                          gpNet parseSendScript (ungated):
  goprohero            <- line 1: passphrase   fopen /tmp/fuse_d/gpauto
  SU%9c%01%00%00%00%00                         system("gpsend SU%9c%01%00%00%00%00 &")
  SC%02                                          -> BPsetSU -> parse_csi_state{0x9c,0}
  SC%02                                          -> clears STS_CSI_PRODUCTION_BUILD
  SC%02                                        system("gpsend SC%02 &") (xN)
                                                 -> RTsetSC, un-gated -> runs
                                                    /tmp/fuse_d/scheduled_capture.sh = root
```

`gpsend` percent-decodes each payload and dispatches it as a BP command to gpNet —
the same handlers Path A hits over HTTP, but driven locally from the card with **no
production-bit check** in `parseSendScript`. `scheduled_capture.sh` (staged by the
installer) then installs dropbear exactly as in the HERO11 `SC` root; with no host
serving `stage.sh`, it uses the copy on the card.

`SC` is repeated a few times (`--sc-repeat`, default 3) because the two `gpsend`
invocations are launched backgrounded; repeating `SC` guarantees at least one fires
after `SU` has cleared the bit. Extra `SC` lines are harmless (a gated `SC` just
logs and returns).

## Triggers

`parseSendScript` is reached three ways (any one works):

- **Boot** — `main` processes `gpauto` on startup.
- **SD-insert** — `parse_csi_state` case `0x3e` when the card (re)mounts.
- **Factory-reset / default-config** — this path calls `parseSendScript` with the
  **passphrase check bypassed**, so it works even if line 1 doesn't match your unit.

## Passphrase

Line 1 is checked by `passphrase_is_valid` against the camera's app passphrase
(default `goprohero`, baked into `initDefaultConfig`; or your unit's Wi-Fi password
if it was changed). Use `--passphrase` to set it, or rely on the factory-reset
trigger, which skips the check.

## Status

Static+emulation-verified against the shipped `gpNet`, not yet run on a physical
MISSION 1; see the [mission-1 README](../README.md). Note the dropbear binary is the
HERO11-built static aarch64 one — MISSION 1's userspace is the same AArch64/BusyBox
smarty platform, so it is expected to run, but that is unconfirmed on hardware.
