# CLAUDE.md

## 決まり

- 私が作業が終わったと伝えたら、このセッションの名前の先頭に『✅ 完了：』を付けてください。

## このリポジトリについて

- Keychron/qmk_firmware のフォーク。K4 Max・Q0 Max に 2.4GHz で電池残量を送る機能（raw HID 0xA4）を足している。
- 説明・書き込み手順・確認スクリプトは `keychron_battery/` にある。
- ビルド: `keychron_battery/build.sh`（`make keychron/k4_max/<配列>/<ライト>:keychron` など）。
