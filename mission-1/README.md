# GoPro MISSION 1 — root past the production gate

The `SC` root (see the [top-level README](../README.md)) is still present in the
MISSION 1 / MISSION 1 PRO / MISSION 1 PRO ILS firmware (`04.01.00`), but GoPro
added a gate: `gpNet`'s `RTsetSC` handler checks **bit 19 of its global status
word** (`STS_CSI_PRODUCTION_BUILD`) and returns early — *"ignoring sched cap test
on production build"* — before it will run `/tmp/fuse_d/scheduled_capture.sh`.

That gate is **soft**. The bit lives in volatile RAM (zeroed at init) and the only
code that changes it is `parse_csi_state`'s handler for **CSI message tag `0x9c`**:
value `0` clears it, non-zero sets it. The RTOS asserts it after boot; nothing
persists it. So the bypass is: deliver a CSI `{tag=0x9c, value=0}` message to clear
the bit, then fire `SC` as usual.

Two ways to deliver it, both on hardware you own:

| | [Path A](path-a/) — network | [Path B](path-b/) — SD card |
|---|---|---|
| Delivery | two unauthenticated HTTP requests | a `gpauto` file on the card |
| Trigger | you, over USB/Wi-Fi | the camera, at boot / SD-insert / factory-reset |
| Gate clear | `cmd=SU` (`BPsetSU` → `parse_csi_state`) | `gpsend SU…` line (same handler, local) |
| Suspend race | wide (suspend is deferred), but present | **none** — both run locally, back-to-back |
| Needs network | yes | no (USB only to log in afterward) |

Both reuse the repo's dropbear payload and card tooling, so you end up at the same
place as the HERO11 `SC` root: a root shell over SSH.

## Which to use

- **Path B is preferred.** It routes the `SU`→`SC` pair through the camera's own
  SD-card command channel (`parseSendScript` → `gpsend`), which is **not gated** and
  runs the two commands as back-to-back local `system()` calls — so the suspend/
  ordering race that Path A has to win simply doesn't exist. Same physical threat
  model as the existing `SC` card method.
- **Path A** is there when you'd rather not re-seat the card and already have the
  camera on USB or its Wi-Fi AP.

## Status — honest

Verified by **static reverse engineering of the shipped `gpNet`** (SHA-256
`ea8b3201…`, build `133a7d848a91`, extracted from the official `04.01.00` package)
**and by emulating the exact bytes**: feeding `parse_csi_state` a `{0x9c,0}` record
clears the bit, and with the bit clear `RTsetSC(0x02)` reaches
`system("/tmp/fuse_d/scheduled_capture.sh&")`. The unauthenticated transport for
Path A was confirmed in `gpHttpServer` (`gpCameraHandler` → type‑2 `CAT_CGI_BP_CMD`,
`p` percent-decoded with nulls preserved).

**Not yet run on a physical MISSION 1.** The residual unknowns are timing-only: the
real-world suspend/message-ordering window (Path B makes it near-moot) and how fast
the RTOS re-asserts `0x9c=1` after a clear (re-fire if needed). A malformed payload
crashes `gpNet` instead of rooting it (`set_csi_val` requires
`value_len + 5 == decoded_len`); the payloads shipped here are well-formed. Treat
this as **static+emulation-verified, hardware-pending** — the same bar as the
statically-verified models in [`docs/firmware-verification.md`](../docs/firmware-verification.md),
plus emulation.

## Legal / disclosure

Same terms as the top-level README: run it only on hardware you own or are
authorized to test. MISSION 1 is GoPro's *fixed* platform — this is a bypass of that
fix, published for owners and defensive research. If you are GoPro: the production
gate is the right idea, but it's a runtime RAM bit reachable from an unauthenticated
command (`SU`/`BPsetSU`) and from the SD-card `gpauto` channel; consider gating the
CSI `0x9c` writer and the `gpauto`/`gpsend` path too. Please keep shipping firmware
we can own.
