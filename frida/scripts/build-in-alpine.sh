#!/bin/sh
# 兼容入口：16.x 走原脚本（已改名 build-in-alpine-16.sh），17.x 走 meson 路线。
set -eu
V="${FRIDA_VERSION:-16.1.4}"
case "$V" in
  16.*|17.*) [ -f /w/frida/scripts/build-in-alpine-17.sh ] || V=16.1.4 ;;
esac
case "$V" in
  17.*) exec sh /w/frida/scripts/build-in-alpine-17.sh ;;
  *)    exec sh /w/frida/scripts/build-in-alpine-16.sh ;;
esac
