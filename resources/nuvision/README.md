# NuVision 8" Tablet Drivers & Scripts

WiFi, Bluetooth, audio and accelerometer fixes for the NuVision 8" tablet
(OEM board: TMAX TM800W610L, Atom x5-Z8300 Cherry Trail).

---

## 📦 What This Does

- Broadcom BCM43430 SDIO WiFi/Bluetooth firmware, including the board NVRAM
  `brcmfmac43430a0-sdio.TMAX-TM800W610L.txt` (US country code + BT coexistence)
- Intel SST audio firmware
- Accelerometer mount matrix (KIOX000A) so auto-rotate is the right way up
- A boot service that reloads `brcmfmac` and brings WiFi up

---

## 🚀 Install

Run linux-mod and pick **Drivers & Hardware → NuVision 8in Tablet Fixes**
(`drivers_nuvision` in `modules/drivers.sh`), then reboot.

Or copy the files manually:

```bash
sudo cp wifi-bluetooth-drivers/* /lib/firmware/brcm/
sudo cp audio-drivers/* /lib/firmware/intel/
sudo install -m 755 wifi-startup.sh /usr/local/bin/wifi-startup.sh
sudo cp wifi-startup.service /etc/systemd/system/
sudo systemctl enable wifi-startup.service
```

---

## 📝 Notes & Troubleshooting

- The kernel loads `brcm/brcmfmac43430a0-sdio.TMAX-TM800W610L.txt` first (matched
  from DMI), then falls back to `brcmfmac43430a0-sdio.txt`. Both hold the same NVRAM.
- WiFi uses the in-kernel `brcmfmac` driver. Don't install `broadcom-wl`; it's for
  PCIe Broadcom cards.
- Check what firmware loaded: `journalctl -k -b | grep brcmfmac`

---

## 📄 License

MIT © PiercingXX
