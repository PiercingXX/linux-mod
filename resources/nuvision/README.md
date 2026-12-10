# NuVision 8" Tablet Drivers & Fixes

For the NuVision 8" tablet (OEM board: TMAX TM800W610L, Atom x5-Z8300 Cherry Trail).

---

## 🚀 Install

Run linux-mod and pick **Drivers & Hardware → NuVision 8in Tablet Fixes**
(`drivers_nuvision` in `modules/drivers.sh`), then reboot.

---

## 📦 What It Does

| Problem | Fix |
|---|---|
| WiFi needs board NVRAM | `brcmfmac43430a0-sdio.TMAX-TM800W610L.txt` (US country code + BT coexistence), also installed as the generic `brcmfmac43430a0-sdio.txt` |
| Random WiFi drops | `options brcmfmac roamoff=1`: the 2017 43430a0 firmware's roaming crashes `brcmf_bss_roaming_done` |
| WiFi latency spikes | NetworkManager `wifi.powersave = 2` |
| Bluetooth stutter | `btc_mode=1` coexistence params in the NVRAM |
| Suspend kills WiFi / crashes kernel | sleep targets masked, GDM/GNOME idle-suspend off, plus a `system-sleep` hook that reloads `brcmfmac` if it's ever re-enabled |
| No brightness control | `pwm-lpss pwm-lpss-platform` in the initramfs so the DSI backlight probes before i915 |
| Upside-down auto-rotate | hwdb mount matrix for the `KIOX000A` accelerometer |
| Missing regulatory db | `wireless-regdb` |

---

## 📝 Notes

- WiFi uses the in-kernel `brcmfmac` driver. Don't install `broadcom-wl`; it's for
  PCIe Broadcom cards.
- Check what firmware loaded: `journalctl -k -b | grep brcmfmac`
- Check backlight: `/sys/class/backlight/intel_backlight` should exist.

---

## 📄 License

MIT © PiercingXX
