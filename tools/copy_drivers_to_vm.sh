#!/bin/sh
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
host=localhost
port=2222
destination="root@$host:/root/"
cycle="$root/driver/rgb_ioctl_cycle.py"
fade="$root/driver/rgb_ioctl_fade.py"
staging=$(mktemp -d)
trap 'rm -rf -- "$staging"' EXIT

for stage_dir in "$root"/driver/stages/[0-9][0-9]-*; do
    stage=${stage_dir##*/}
    set -- "$root/.build/buildroot-output/$stage/target/lib/modules"/*/kernel/samples/rust/rgb.ko
    if [ ! -f "$1" ]; then
        printf 'Module missing for %s. Run make image RGB_DRIVER_STAGE=%s.\n' "$stage" "$stage" >&2
        exit 1
    fi
    if [ "$#" -ne 1 ]; then
        printf 'Multiple built modules found for %s.\n' "$stage" >&2
        exit 1
    fi
    cp -- "$1" "$staging/rgb-${stage%%-*}.ko"
done

for script in "$cycle" "$fade"; do
    if [ ! -f "$script" ]; then
        printf 'Missing file: %s\n' "$script" >&2
        exit 1
    fi
done

copy_to_vm() {
    LC_ALL=C scp -O -P "$port" -o StrictHostKeyChecking=accept-new \
        "$staging"/rgb-*.ko "$cycle" "$fade" "$destination"
}

error_log="$staging/scp.stderr"
if copy_to_vm 2>"$error_log"; then
    cat "$error_log" >&2
else
    status=$?
    cat "$error_log" >&2
    if ! grep -Fq 'REMOTE HOST IDENTIFICATION HAS CHANGED!' "$error_log"; then
        exit "$status"
    fi

    printf 'Removing the old SSH host key for [%s]:%s and retrying.\n' "$host" "$port" >&2
    ssh-keygen -R "[$host]:$port"
    copy_to_vm
fi

printf 'Drivers and Python clients copied to %s\n' "$destination"
