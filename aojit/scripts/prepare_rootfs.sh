#!/bin/bash
# Build the Minis app's bundled rootfs exactly as MinisRoot's
# deps/prepare_alpine_rootfs.sh does (Alpine minirootfs 3.21.0 aarch64 ->
# fakefsify -> the same configure step), without the zip step.
# The configure_rootfs() body below is copied verbatim from that script
# (OpenMinis / doimty MinisRoot, GPL-3.0).
#
# usage: prepare_rootfs.sh <fakefsify> <out dir>    (writes <out dir>/alpine-rootfs)
#   CACHE_DIR   where the minirootfs tarball is kept (default: <out dir>/.cache)
set -euo pipefail
FAKEFSIFY=$1
OUTPUT_DIR=$2
CACHE_DIR="${CACHE_DIR:-$OUTPUT_DIR/.cache}"
ALPINE_VERSION="${ALPINE_VERSION:-3.21}"
ALPINE_MINOR="${ALPINE_MINOR:-0}"
ALPINE_ARCH="aarch64"
ALPINE_MIRROR="https://dl-cdn.alpinelinux.org/alpine"
log_info() { echo "ℹ️  $1"; }
log_success() { echo "✅ $1"; }
log_error() { echo "❌ $1"; exit 1; }

ROOTFS_FILE="alpine-minirootfs-${ALPINE_VERSION}.${ALPINE_MINOR}-${ALPINE_ARCH}.tar.gz"
mkdir -p "$CACHE_DIR" "$OUTPUT_DIR"
if [ ! -f "$CACHE_DIR/$ROOTFS_FILE" ]; then
    curl -fsSL --retry 5 -o "$CACHE_DIR/$ROOTFS_FILE.tmp" "${ALPINE_MIRROR}/v${ALPINE_VERSION}/releases/${ALPINE_ARCH}/${ROOTFS_FILE}"
    mv "$CACHE_DIR/$ROOTFS_FILE.tmp" "$CACHE_DIR/$ROOTFS_FILE"
fi
rm -rf "$OUTPUT_DIR/alpine-rootfs"
"$FAKEFSIFY" "$CACHE_DIR/$ROOTFS_FILE" "$OUTPUT_DIR/alpine-rootfs"
[ -d "$OUTPUT_DIR/alpine-rootfs/data" ] && [ -f "$OUTPUT_DIR/alpine-rootfs/meta.db" ] || log_error "fakefsify failed"

# ---- verbatim from deps/prepare_alpine_rootfs.sh ----
configure_rootfs() {
    log_info "Configuring rootfs for iSH..."

    local ROOTFS_DATA="$OUTPUT_DIR/alpine-rootfs/data"

    # Create necessary directories
    mkdir -p "$ROOTFS_DATA/dev"
    mkdir -p "$ROOTFS_DATA/proc"
    mkdir -p "$ROOTFS_DATA/sys"
    mkdir -p "$ROOTFS_DATA/tmp"
    mkdir -p "$ROOTFS_DATA/run"
    mkdir -p "$ROOTFS_DATA/root"
    mkdir -p "$ROOTFS_DATA/home"

    # Configure /etc/passwd - set root shell
    if [ -f "$ROOTFS_DATA/etc/passwd" ]; then
        # Ensure root has /bin/sh as shell
        sed -i.bak 's|^root:.*|root:x:0:0:root:/root:/bin/sh|' "$ROOTFS_DATA/etc/passwd"
        rm -f "$ROOTFS_DATA/etc/passwd.bak"
    fi

    # Configure /etc/profile for better shell experience
    cat >> "$ROOTFS_DATA/etc/profile" << 'EOF'

# MinisApp iSH Configuration
export PS1='\u@minis:\w\$ '
export TERM=xterm-256color
export HOME=/root
export LANG=C.UTF-8
export CHARSET=UTF-8
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/opt/bin

# Aliases
alias ll='ls -la'
alias la='ls -A'
alias l='ls -CF'
alias grep='grep --color=auto'

cd ~
EOF

    # Create /etc/motd
    cat > "$ROOTFS_DATA/etc/motd" << 'EOF'

  __  __ _       _        _    _ _
 |  \/  (_)_ __ (_)___   | |  (_) |_ ___
 | |\/| | | '_ \| / __|  | |  | | __/ _ \
 | |  | | | | | | \__ \  | |__| | ||  __/
 |_|  |_|_|_| |_|_|___/  |____|_|\__\___|

 Welcome to MinisApp Linux Shell
 Alpine Linux aarch64 on iSH-ARM64 Emulator

EOF

    # Configure /etc/inittab for single user mode (iSH handles tty)
    cat > "$ROOTFS_DATA/etc/inittab" << 'EOF'
::sysinit:/sbin/openrc sysinit
::sysinit:/sbin/openrc boot
::wait:/sbin/openrc default
::ctrlaltdel:/sbin/reboot
::shutdown:/sbin/openrc shutdown
EOF

    # Configure resolv.conf for DNS
    cat > "$ROOTFS_DATA/etc/resolv.conf" << 'EOF'
nameserver 8.8.8.8
nameserver 8.8.4.4
EOF

    # Configure APK repositories
    cat > "$ROOTFS_DATA/etc/apk/repositories" << EOF
https://dl-cdn.alpinelinux.org/alpine/v${ALPINE_VERSION}/main
https://dl-cdn.alpinelinux.org/alpine/v${ALPINE_VERSION}/community
EOF

    log_success "Rootfs configured"
}

# ---- end of verbatim copy ----

configure_rootfs
rm -f "$OUTPUT_DIR/alpine-rootfs"/*.db-shm "$OUTPUT_DIR/alpine-rootfs"/*.db-wal
echo "$ROOTFS_FILE" > "$OUTPUT_DIR/alpine-rootfs.source"
log_success "rootfs ready: $OUTPUT_DIR/alpine-rootfs ($ROOTFS_FILE)"
