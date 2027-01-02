#!/bin/bash
# Makes the emulator as small as the TV it stands for: tv-weak.sh <MB>. The emulator raises any
# smaller memory to 1536 MB by itself, so what is over <MB> is taken here, with random data in a
# memory disk and no swap to push it out to. Fails when it could not, so no result is from a
# bigger TV than it says.
want=${1:?MB}
info() { adb shell cat /proc/meminfo | tr -d '\r' | awk -v k="$1:" '$1==k {print int($2/1024)}'; }
adb wait-for-device
adb shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'
adb root >/dev/null; sleep 3; adb wait-for-device
[ "$(adb shell id -u | tr -d '\r')" = 0 ] || { echo "STOP: no root, the memory stays as it is"; exit 1; }
adb shell 'swapoff -a 2>/dev/null; for s in $(tail -n +2 /proc/swaps | cut -d" " -f1); do swapoff $s; done; true'
total=$(info MemTotal); take=$((total - want)); before=$(info Shmem)
if [ "$take" -gt 0 ]; then
  adb shell "mkdir -p /data/local/tmp/full && mount -t tmpfs -o size=$((take + 8))m tmpfs /data/local/tmp/full && dd if=/dev/urandom of=/data/local/tmp/full/x bs=1048576 count=$take 2>/dev/null"
fi
taken=$(( $(info Shmem) - before )); left=$((total - taken)); swap=$(adb shell tail -n +2 /proc/swaps | grep -c .)
line="Memory: $left MB usable of $total MB, asked for $want MB; swaps: $swap; cores online: $(adb shell cat /sys/devices/system/cpu/online | tr -d '\r'); free now: $(info MemAvailable) MB"
echo "$line"; echo "$line" > weak.txt
[ "$left" -le $((want + 40)) ] && [ "$swap" = 0 ] || { echo "STOP: the TV is not that weak"; exit 1; }
