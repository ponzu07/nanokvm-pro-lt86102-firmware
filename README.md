# nanokvm-pro-lt86102-firmware

[日本語](README.ja.md)

Unofficial firmware for the LT86102UXC HDMI splitter in the Sipeed NanoKVM-Pro.

The stock firmware drops HPD for about 2 of every 6 seconds while there is no video signal. If the BIOS looks for a monitor during that time, nothing is shown until the OS loads its display driver. This firmware keeps HPD on.

If the PC could not read the EDID, the firmware reconnects once so the PC reads it again. Modes the KVM can't capture, such as 1440p at 144 Hz, are hidden from the PC, so the pass-through monitor can't use them either.

## Build

```sh
cargo run    # writes build/
cargo test
```

## Flash

At your own risk.

Put these files in `/root/lt86102-backup/` on the KVM:

- `flash.sh`, `verify.py`
- `build/lt86102[XX].bin` (XX changes with each build), `build/lt86102_full.bin`
- the stock firmware, built from the `stock` tag and renamed to `lt86102_original[68].bin` and `lt86102_original_full.bin`
- [nanokvm_update_86102](https://github.com/sipeed/NanoKVM-UserApps/tree/e734dc2db5/apps/HW-UP)

```sh
cd /root/lt86102-backup
chmod +x nanokvm_update_86102
python3 verify.py lt86102_original_full.bin    # stop unless "mismatch 0"
sh flash.sh 'lt86102[XX].bin' lt86102_full.bin
```

HDMI stops for about 10 seconds.

## License

MIT
