#!/bin/bash
#
# (C) 2025, Roberto A. Foglietta <roberto.foglietta@gmail.com> - 3-clause BSD
#
# Random-write benchmark of a USB stick with fio.
#
# Usage: usbstick-benchmark.sh /dev/sdX [directory-on-that-stick]
#
# Runs three passes (1 job, nproc/2 jobs, nproc jobs) so the total queue depth
# stays about nproc, using up to half of the free space (max 1 GiB in total).
#
################################################################################
set +o noclobber
set +u
set -e

dev=${1#/dev/}
tdir=${2:-.}

if [ -z "$dev" ] || [ ! -b "/dev/$dev" ]; then
    echo "Usage: $(basename "$0") /dev/sdX [directory-on-that-stick]" >&2
    exit 1
fi
if ! command -v fio >/dev/null; then
    echo "ERROR: fio is not installed" >&2
    exit 1
fi

lsblk -o VENDOR,MODEL,REV,TYPE,SIZE,NAME,SCHED "/dev/$dev" | head -n2
cd "$tdir"

# half of the free space, in MiB, capped so a pass ends in reasonable time
free_mb=$(df -Pm . | awk 'NR==2 {print $4}')
size_mb=$((free_mb / 2))
[ "$size_mb" -gt 1024 ] && size_mb=1024
if [ "$size_mb" -lt 16 ]; then
    echo "ERROR: not enough free space in $(pwd)" >&2
    exit 1
fi

nthr=$(nproc)
ncpu=$((nthr > 1 ? nthr / 2 : 1))

jobs_list=(1 "$ncpu" "$nthr")
ques_list=("$nthr" 2 1)

for n in 0 1 2; do
    jobs=${jobs_list[n]}
    ques=${ques_list[n]}
    size=$((size_mb / jobs))M
    lgfn="fio-$dev-$size-$jobs-$ques.log"
    echo
    echo "FIO random write: size=$size per job, jobs=$jobs, iodepth=$ques"
    fio --name=usbtest --rw=randwrite --ioengine=posixaio --end_fsync=1 \
        --bs=4k --size="$size" --numjobs="$jobs" --iodepth="$ques" \
        --runtime=60 --unlink=1 --group_reporting \
        --output="$lgfn"
    grep -E "^ +WRITE:" "$lgfn" || tail -n3 "$lgfn"
done

exit 0
