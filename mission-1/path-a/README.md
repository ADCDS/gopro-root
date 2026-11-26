# Path A — root MISSION 1 over the network

Two unauthenticated HTTP requests: `SU` clears the production gate, `SC` runs the
dropbear payload as root. Everything after the gate clear is the repo's normal
`SC` root, so you get a root shell over SSH exactly like on the HERO11.

## Requirements

- MISSION 1 (04.01.00) on **USB** (preferred) or joined to its **Wi-Fi AP**.
- An SD card prepared with the standard installer (dropbear payload + your auth
  choice). Path A does **not** prepare the card — it only triggers.
- Host tools: `curl`, plus whatever `scripts/arm.sh` needs (`python3`, `ssh`).

## Use

```bash
# 1. once: stage the dropbear payload on the card (same as HERO11)
./scripts/install-card.sh /media/$USER/<CARD>            # or --pubkey / --password / --key-only
#    put the card back in the camera.

# 2. root it (camera on USB, or joined to its Wi-Fi AP)
./mission-1/path-a/arm-net.sh                 # auto-detect USB vs Wi-Fi
./mission-1/path-a/arm-net.sh --usb           # force USB  (default 172.23.148.51)
./mission-1/path-a/arm-net.sh --wifi          # force Wi-Fi (default 10.5.5.9)
RETRIES=6 ./mission-1/path-a/arm-net.sh       # more attempts

# 3. log in
ssh root@172.23.148.51        # USB
ssh root@10.5.5.9             # Wi-Fi
```

Wi-Fi is off after every boot; bring it up first (`./scripts/wifi-on.sh`, Bluetooth)
or enable Wireless Connections on the camera, then join its AP.

## How it works

```
GET /gp/gpCamera?cmd=SU&p=%9C%01%00%00%00%00
      -> BPsetSU -> parse_csi_state({tag=0x9c, value=0}) -> clears STS_CSI_PRODUCTION_BUILD (bit 19)
GET /gp/gpCamera?cmd=SC&p=%02
      -> RTsetSC: bit 19 now clear -> system("/tmp/fuse_d/scheduled_capture.sh&") as root
```

`arm-net.sh` sends `SU`, then hands off to `scripts/arm.sh` for the `SC` trigger,
the dropbear staging and the SSH check. If a run doesn't land root (a bare HTTP 200
on `SC` with nothing on tcp/22 means the gate was still set — the RTOS re-asserted
it), the script re-clears the gate and retries, up to `RETRIES` times.

## Caveats (why Path B is more reliable)

- `BPsetSU` also *requests* a camera **suspend**. Static analysis shows it's
  deferred (not a synchronous link teardown), so the window to land `SC` is wide —
  but it's a real race, and only a hardware run proves the margin. Prefer **USB on
  external power**, where the suspend path is further inhibited.
- The RTOS may re-assert the production bit between `SU` and `SC`; hence the retry
  loop. If Path A is flaky on your unit, use [Path B](../path-b/) — it fires `SU`
  and `SC` as back-to-back *local* commands on the camera, with no network round
  trip, so the race effectively disappears.
- Not yet confirmed on physical hardware; see the [mission-1 README](../README.md).
