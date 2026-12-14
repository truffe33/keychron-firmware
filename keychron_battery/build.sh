#!/usr/bin/env bash
# K4 Max（全配列）と Q0 Max の電池報告つきファームウェアをビルドし、
# keychron_battery/dist/ に *_battery.bin として置く。
# 前提: arm-none-eabi-gcc・dfu-util（dfu-suffix）・QMK の Python 依存（qmk コマンド）が入っていること。
set -euo pipefail
cd "$(dirname "$0")/.."
git submodule update --init --depth 1 lib/chibios lib/chibios-contrib lib/printf lib/lufa
export QMK_HOME="$PWD"
mkdir -p keychron_battery/dist
for t in k4_max/ansi/rgb k4_max/ansi/white k4_max/iso/rgb k4_max/iso/white \
         k4_max/jis/rgb k4_max/jis/white q0_max/encoder; do
    make "keychron/$t:keychron" SKIP_GIT=yes
    name="keychron_$(echo "$t" | tr / _)"
    cp "${name}_keychron.bin" "keychron_battery/dist/${name}_battery.bin"
done
(cd keychron_battery/dist && sha256sum ./*.bin)
