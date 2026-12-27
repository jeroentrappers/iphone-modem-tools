# iphone-modem-tools

Userspace for the Qualcomm modems of two iPhones under Linux:

- **iPhone 6s / 6s Plus** (N71/N66, Apple "Mav13", on PCIe through MHI): firmware load, activation, GNSS.
  The kernel side is in OrchardLinux/linux (#250: `mhi_pci_generic` apple-mav13, the baseband pwrctrl, the WWAN
  Sahara port; #251: rmnet with Apple's uplink trailer).
- **iPhone 6** (N61, "Mav10", an MDM9625 on HSIC USB): the same steps over usbfs, plus a small cellular daemon.

Tested on one iPhone 6s (N71m) and one iPhone 6. Everything here is research code: it works on those phones,
with rough edges. It never places calls or sends SMS.

## What the modem needs that is not in an IPSW

The modem is flashless: Linux has to send it every image at each boot, and some of them are **personal to each
phone**. Take them from the phone's own iOS (jailbroken, root SSH; `host/bbcollect` does it read-only), and never
share them:

| What | Where on iOS | Used for |
|---|---|---|
| Personalized firmware: `sbl1.mbn` (signed for this phone), `bbticket.der`, and the other images | `/usr/local/standalone/firmware/Baseband/Mav13/` (6s), `.../Mav10/` (6) | BHI / Sahara |
| Remote EFS | `/private/var/wireless/baseband_data/bbfs/efs1.bin` | Sahara image 16 |
| Provisioning and RF calibration (FDR) | `/System/Library/Caches/com.apple.factorydata/bbpv-*`, `bbcl-*` | Sahara PROV / CAL (`bbload/fdr2mbn.py`) |
| Activation ticket | CommCenter's `com.apple.commcenter.device_specific_nobackup.plist` | `bbact` (`bbact/ticket.py` extracts it) |

**`sbl1.mbn` must be this phone's personalized copy.** The IPSW's `sbl1.mbn` (same size) is taken by the boot ROM
over BHI with a success status, but the modem then stays in PBL (EXECENV 0, MHI never READY). Only `sbl1.mbn`
differs from the IPSW; the other images are the same.

## iPhone 6s: boot to a registered radio

On the phone (paths as `iphone6s/modem-check` and `iphone6s/modem-start` use them):

```
/lib/firmware/apple/mav13/sbl1.mbn           personalized sbl1 (the kernel sends it over BHI at probe;
                                             with MHI built in, it must be in the initramfs)
/data/baseband/Baseband/Mav13/               the firmware directory, with bbticket.der
/data/baseband/baseband_data/bbfs/efs1.bin   remote EFS
/data/baseband/fdr/prov-mi.bin, cal-mi.bin   from fdr2mbn.py
/data/baseband/activation-ticket.der         from ticket.py
```

1. Power and BHI: the kernel (pwrctrl + `mhi_pci_generic`) powers the modem and sends SBL1. SBL1 then opens the
   Sahara channel, `/dev/wwan0sahara0`.
2. `bbload -m /dev/wwan0sahara0 -d /data/baseband/Baseband/Mav13`: the Maverick session (root manifest with
   `bbticket.der`), then 11 image sessions: 25, 23, 16, PROV, CAL, CFG, 29, 31, 8, 28, 6. Mission mode follows:
   `/dev/wwan0qmi0`, `wwan0at0`, `wwan0qcdm0`.
3. `bbact -d /dev/wwan0qmi0 -t activation-ticket.der activate13`: iOS 15's order for Mav13 (BSP 0xB00C register,
   0xB001, state indications, 0xB00D with the ticket when the modem reports "ready", until "activated").
4. Radio online: QMI DMS Set Operating Mode (`qmicli --dms-set-operating-mode=online`, or the `bbact replay`
   line in `modem-start`).
5. Mobile data: `rmnetlink mhi_hwip0 rmnet0 1` (rmnet with ingress deaggregation and Apple's uplink trailer),
   then a WDS start network.
6. GNSS: `gnssd -d /dev/wwan0qmi0`, receive-only, on its own QMI PDS client, while `/tmp/gps/want` exists.
   Start it after the radio goes online: the other order reset the modem. On the 6s it has seen satellites; a
   position fix has not been tried yet.

`modem-check` runs steps 1-2 with diagnostics (MHI registers, GPIO state) into `/run/modem-check.txt`;
`modem-start` runs the whole sequence at boot.

Not implemented: "refs" (syncing the modem's EFS back to storage; the modem gets the same `efs1.bin` at every
boot), and Apple's DART map/unmap message. Turning the modem's power off and on in a running boot does not
bring it back; reboot.

## iPhone 6

`iphone6/bbup` powers the modem and the HSIC host, `bbstart` adds the Sahara load (`bbload` over usbfs) and
`qmi_wwan`, `bbnet` activates (`bbact activate`) and waits for registration, `bbkeep` sends iOS's keep-alive,
`bbdata` starts a data call over QMAP. `celld` and `cellular` keep that state as a daemon (radio, mobile data,
tethering, APN in `/data/cell`).

## Build

```
CC=aarch64-linux-musl-gcc ./build.sh     # or any aarch64 musl compiler, e.g. clang --target=aarch64-linux-musl
```

Static binaries land in `out/`: `bbload`, `bbact`, `gnssd`, `gpio`, `gpioline`, `rmnetlink`. The shell scripts run
as they are (busybox sh). `bbact replay` also takes QMI request files recorded from iOS ("SVC MSG HEXTLVS" per line).

Comments in the sources cite `re/*.md`: those are the author's research notes, not included here.

## License

GPL-3.0 (see `LICENSE`).
