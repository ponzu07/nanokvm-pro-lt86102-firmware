#!/bin/sh
# 使い方: flash.sh <書き込むイメージ[CRC].bin> <読み戻しと比べる64KBのイメージ.bin>
# 公式のツールで書き込み、読み戻して確かめる。3回失敗したら元のFWに戻す。
cd /root/lt86102-backup || exit 1
IMG="$1"; FULL="$2"; ORIG="lt86102_original[68].bin"; ORIGFULL=lt86102_original_full.bin
# 書き込む間だけ止めるサービス
SERVICES="${SERVICES:-kvmcomm}"
log(){ echo "$(date +%T) $*"; }
G=/sys/class/gpio
cycle(){ echo 6 > $G/export 2>/dev/null; echo out > $G/gpio6/direction; echo 0 > $G/gpio6/value; sleep 0.3; echo 1 > $G/gpio6/value; sleep 0.3; echo 6 > $G/unexport; }
finish(){ cycle; lsmod | grep -q '^lt6911_manage' || insmod /kvmcomm/ko/lt6911_manage.ko; log "insmod rc=$?"; systemctl start $SERVICES; log "services: $(systemctl is-active $SERVICES nanokvm | tr '\n' ' ')"; log "RESULT $1"; }
for f in "$IMG" "$FULL" "$ORIG" "$ORIGFULL" verify.py nanokvm_update_86102; do [ -f "$f" ] || { log "missing $f"; exit 1; }; done
write(){ n=1; while [ $n -le 3 ]; do ./nanokvm_update_86102 "$1" > write_$3_$n.log 2>&1; log "$3 attempt $n tool rc=$? $(grep -v 'Wrote' write_$3_$n.log | tr '\n' ' ')"; if python3 -I verify.py "$2"; then return 0; fi; n=$((n+1)); sleep 2; done; return 1; }
log "start $IMG"
systemctl stop $SERVICES; sleep 1
rmmod lt6911_manage || { log "rmmod failed"; systemctl start $SERVICES; log "RESULT not-written"; exit 1; }
if write "$IMG" "$FULL" new; then finish written-and-verified; exit 0; fi
log "new image failed to verify, restoring original"
if write "$ORIG" "$ORIGFULL" orig; then finish restored-original; exit 2; fi
finish FAILED-both; exit 3
