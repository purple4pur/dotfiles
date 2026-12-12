#!/usr/bin/env bash
# Mount/umount a device. Uses the system default driver, except NTFS which
# gets ntfs-3g (files owned by the invoking user).
set -euo pipefail

PROG=${0##*/}

usage() {
    cat <<EOF
usage: $PROG <dev_path> <path>   mount <dev_path> on <path>
       $PROG <path>              unmount <path>
       $PROG -u <path>           unmount <path>

examples:
  $PROG /dev/sdb1 backup-disk
  $PROG /dev/sdb1 /home/purple4pur/mnt/usb
  $PROG -u backup-disk
EOF
}

die() {
    printf '%s: %s\n' "$PROG" "$*" >&2
    exit 1
}

# Ownership the mounted files should get (works under sudo too).
owner_uid=${SUDO_UID:-$(id -u)}
owner_gid=${SUDO_GID:-$(id -g)}

if (( EUID == 0 )); then
    SUDO=()
elif command -v sudo >/dev/null 2>&1; then
    SUDO=(sudo)
else
    SUDO=()
fi

do_umount() {
    local target
    target=$(realpath -m -- "$1")
    mountpoint -q -- "$target" 2>/dev/null || die "$target is not a mount point"
    "${SUDO[@]}" umount -- "$target"
    printf 'unmounted %s\n' "$target"
}

want_umount=0
case ${1:-} in
    -u|--umount|--unmount) want_umount=1; shift ;;
    -h|--help) usage; exit 0 ;;
esac

if (( want_umount || $# == 1 )); then
    (( $# == 1 )) || { usage >&2; exit 2; }
    do_umount "$1"
    exit 0
fi

(( $# == 2 )) || { usage >&2; exit 2; }

dev=$1
target=$(realpath -m -- "$2")

[[ -b $dev ]] || die "$dev: not a block device"
mountpoint -q -- "$target" 2>/dev/null &&
    die "$target is already a mount point (unmount first: $PROG -u $(printf '%q' "$target"))"

created=0
if [[ ! -d $target ]]; then
    mkdir -p -- "$target" 2>/dev/null || "${SUDO[@]}" mkdir -p -- "$target"
    created=1
fi
if (( created )); then
    [[ $(stat -c %u:%g -- "$target") == "$owner_uid:$owner_gid" ]] ||
        "${SUDO[@]}" chown "$owner_uid:$owner_gid" -- "$target"
fi

fstype=$(lsblk -no FSTYPE -- "$dev" 2>/dev/null | head -n1 || true)
if [[ -z $fstype ]]; then
    fstype=$(blkid -s TYPE -o value -- "$dev" 2>/dev/null | head -n1 || true)
fi

# Ownership options apply only to filesystems without a native ownership model.
own=", uid=$owner_uid gid=$owner_gid"
case ${fstype,,} in
    vfat|exfat|ntfs) opts="uid=$owner_uid,gid=$owner_gid,umask=022,noatime" ;;
    *)               opts=noatime; own= ;;
esac
if [[ ${fstype,,} == ntfs ]]; then
    "${SUDO[@]}" mount -t ntfs-3g -o "$opts" -- "$dev" "$target"
    printf 'mounted %s (ntfs-3g%s) on %s\n' "$dev" "$own" "$target"
else
    # Let mount pick the system default driver for the detected fstype.
    "${SUDO[@]}" mount -o "$opts" -- "$dev" "$target"
    printf 'mounted %s (%s%s) on %s\n' "$dev" "${fstype:-auto}" "$own" "$target"
fi
