#!/bin/sh
set -eu

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
deck=${1:-pres_rust_drv}
case "$deck" in
    pres_rust_drv) serve_target=slides ;;
    pres_rust_drv_solo) serve_target=slides-solo ;;
    *)
        echo "Usage: $0 [pres_rust_drv|pres_rust_drv_solo]" >&2
        exit 2
        ;;
esac
deck_path="slides/$deck"
url="http://${HOST:-127.0.0.1}:${PORT:-8000}/$deck_path/"

command -v podman >/dev/null 2>&1 || {
    echo "podman is required" >&2
    exit 1
}
command -v curl >/dev/null 2>&1 || {
    echo "curl is required" >&2
    exit 1
}
curl -fsS "$url" >/dev/null || {
    echo "Start the presentation with 'make $serve_target' before exporting the PDF." >&2
    exit 1
}

podman run --network host --userns=keep-id --rm \
    -v "$root/$deck_path:/data:Z" \
    localhost/rgb-driver-slides-pdf:latest "${url}?print-pdf#/"

printf 'PDF saved as %s/linux_rust_drivers.pdf\n' "$deck_path"
