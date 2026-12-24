# nanokvm-pro-lt86102-firmware

[English](README.md)

SipeedのNanoKVM-Proに載っているHDMI分配チップ(LT86102UXC)の非公式FW。

元のFWは、映像信号がない間、約6秒のうち約2秒は接続検知(HPD)を切る。BIOSがその間にモニターを探すと、OSの画面ドライバーが動くまで映らない。このFWは接続検知を切らない。

EDIDを読めなかったPCには、1回だけつなぎ直して読み直させる。1440p/144Hzなど、KVMが取り込めないモードはPCに見せない(パススルー先のモニターでも選べなくなる)。

## ビルド

```sh
cargo run    # build/に書き込み用のファイルを作る
cargo test
```

## 書き込み

自己責任で行う。

KVMの`/root/lt86102-backup/`に次のファイルを置く。

- `flash.sh`、`verify.py`
- `build/lt86102[XX].bin`(XXはビルドごとに変わる)、`build/lt86102_full.bin`
- `stock`タグをビルドした元のFW。名前を`lt86102_original[68].bin`と`lt86102_original_full.bin`に変える
- [nanokvm_update_86102](https://github.com/sipeed/NanoKVM-UserApps/tree/e734dc2db5/apps/HW-UP)

```sh
cd /root/lt86102-backup
chmod +x nanokvm_update_86102
python3 verify.py lt86102_original_full.bin    # 「mismatch 0」と出なければやめる
sh flash.sh 'lt86102[XX].bin' lt86102_full.bin
```

約10秒間、HDMIが止まる。

## ライセンス

MIT
