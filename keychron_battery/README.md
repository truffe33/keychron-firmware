# K4 Max・Q0 Max：2.4GHz で電池残量を PC へ送るファームウェア

Keychron 純正のファームウェア（このリポジトリの `2025q3` ブランチ）に、電池の報告を raw HID で PC へ送る機能だけを足したものです。キー配置・ライト・ほかの動きは純正のままです。

> 実機ではまだ試していません。ビルドが通ることまで確かめています。

## 何が変わるか

- **2.4GHz でつながっている間**、キーボードの側から **約2秒ごと** に、電池の報告（コマンド `0xA4`）を受信機（Keychron Link）へ送ります。受信機は PC からキーボードへの要求を中継しないため、キーボードから送る形にしています。
- **ケーブルでつないでいる間** は、PC から `0xA4` を送ると同じ形の報告を返します。電池の測り方は純正のまま変えていないため、ケーブルのときは電圧を測り直しません。残量・電圧は最後に（2.4GHz・Bluetooth でつながっていたときに）測った値です。充電の状態はそのときの値です。
- Bluetooth では送りません（Windows が Bluetooth の電池情報として読めるため）。
- `0xA2`（対応機能）の返事に「電池報告に対応」の印（`FEATURE_BATTERY`、byte 2 の bit 2）が付きます。

### 報告の形（raw HID 32バイト）

有志の実装（[OutersGIT/k10he-battery-firmware](https://github.com/OutersGIT/k10he-battery-firmware)・[OutersGIT/q1he-battery-firmware](https://github.com/OutersGIT/q1he-battery-firmware)・[luka223/qmk_firmware](https://github.com/luka223/qmk_firmware/tree/q1he-battery-monitor)）と、Keychron 本家への提案（[issue 471](https://github.com/Keychron/qmk_firmware/issues/471)・[PR 504](https://github.com/Keychron/qmk_firmware/pull/504)）と同じ並びです。PR 504 は byte 1（残量）だけを返す形なので、その上位互換になっています。

| byte | 中身 |
|---|---|
| 0 | `0xA4` |
| 1 | 残量（%、0〜100） |
| 2 | 電圧（mV）の下位 |
| 3 | 電圧（mV）の上位 |
| 4 | 充電：0 = 電池で動作 / 1 = 充電中 / 2 = 満充電 |
| 5 | いまのつなぎ方：`0x01` ケーブル / `0x02` Bluetooth / `0x04` 2.4GHz |
| 6 | 機種 id：**3 = K4 Max / 4 = Q0 Max**（1 = K10 HE、2 = Q1 HE は有志の実装で使用済み） |
| 7〜31 | 0 |

受信機：Keychron Link（VID `0x3434`、PID `0xD030`、usage page `0xFF60`・usage `0x61`）。Windows の HID では先頭に report id（`0x00`）が付いて 33 バイトで読めます。

## 書き込み用のファイル

| キーボード | 配列 | ライト | ファイル |
|---|---|---|---|
| K4 Max | ANSI（英語） | RGB | `keychron_k4_max_ansi_rgb_battery.bin` |
| K4 Max | ANSI（英語） | White | `keychron_k4_max_ansi_white_battery.bin` |
| K4 Max | ISO（欧州） | RGB | `keychron_k4_max_iso_rgb_battery.bin` |
| K4 Max | ISO（欧州） | White | `keychron_k4_max_iso_white_battery.bin` |
| K4 Max | JIS（日本語） | RGB | `keychron_k4_max_jis_rgb_battery.bin` |
| K4 Max | JIS（日本語） | White | `keychron_k4_max_jis_white_battery.bin` |
| Q0 Max | （1種類のみ・ノブ付き） | RGB | `keychron_q0_max_encoder_battery.bin` |

`keychron_battery/build.sh` で作り直せます（`keychron_battery/dist/` に出ます）。

### どの配列か見分ける方法

K4 Max は **配列（ANSI / ISO / JIS）** と **ライト（RGB / White）** の組み合わせで6種類あり、それぞれ別のファイルです。

1. **見た目で**
   - **JIS**：スペースの左右に「英数」「かな」（または「無変換」「変換」）のキーがあり、キーに「かな」の刻印がある。Enter が縦長。
   - **ISO**：Enter が縦長（2段にまたがる）で、左 Shift が短い（右隣にもう1つキーがある）。かなの刻印はない。
   - **ANSI**：Enter が横長の1段で、左 Shift が長い。
   - **RGB / White**：ライトがいろいろな色に光れば RGB、白だけなら White。
2. **確かめる（いちばん確実）**：キーボードをケーブルでつなぎ（切り替えスイッチを「Cable」）、Windows の「デバイス マネージャー」→「ヒューマン インターフェイス デバイス」→ Keychron の項目 →「プロパティ」→「詳細」→「ハードウェア ID」に出る `PID_` のあとの4桁で見分けます。

| PID | 種類 |
|---|---|
| `0A40` | K4 Max ANSI RGB |
| `0A43` | K4 Max ANSI White |
| `0A41` | K4 Max ISO RGB |
| `0A44` | K4 Max ISO White |
| `0A42` | K4 Max JIS RGB |
| `0A45` | K4 Max JIS White |
| `0800` | Q0 Max |

   2.4GHz でつないでいるときは受信機の `D030` しか出ないので、必ずケーブルでつないで見てください。Keychron Launcher でつないだときに表示される機種名にも配列が出ます。

## 書き込みの手順（Keychron Launcher）

Chrome か Edge で https://launcher.keychron.com を開いて行います。1台ずつ作業してください。

> Launcher の画面の言葉（ボタンの名前）は版によって少し違うことがあります。下の名前と少し違っても、同じ役目のボタンを選んでください。

### 1. 今のキー配置を保存する（書き込む前に必ず）

書き込むとキー配置・マクロ・ライトの設定は初期の状態に戻ります（ファームウェアを替えると、保存している設定が読み直されるため）。先にファイルへ保存しておきます。

1. キーボードを **ケーブル** でつなぎ、切り替えスイッチを **Cable** にする。
2. Launcher で「Connect」を押し、出てきた一覧からキーボードを選んで「接続」。
3. 「Keymap」の画面で、キー配置の **書き出し（Export / Save）** を選び、`.json` のファイルを保存する。
   - レイヤーごとに分かれている場合は、すべてのレイヤーを確かめる（書き出しは全レイヤーまとめて保存されます）。
   - マクロを使っている場合は「Macro」の画面も書き出す（または内容をメモする）。
4. 念のため、各レイヤーの画面を写真やスクリーンショットでも残しておく。

### 2. ファームウェアを書き込む

1. Launcher の「Firmware」（ファームウェア更新）の画面を開く。
2. 公式の更新ではなく、**手元のファイルを使う** ボタン（「Local firmware」「Upload」などの名前）を選び、上の表から自分のキーボードに合う `.bin` を選ぶ。
3. 画面の案内に従って、キーボードを **書き込みの状態（bootloader / DFU）** にする：
   - USB ケーブルを抜く → 切り替えスイッチを **Cable** にする → **Esc を押したまま** USB ケーブルを挿す → 1〜2秒したら Esc を離す。
   - Q0 Max は、つまみ（ノブ）の右隣の **Esc** を押したまま挿します。
   - Esc で入れないときは、キーキャップを外した下にある **リセットボタン** を押したまま挿す（K4 Max はスペースキーの下。Q0 Max の位置は Keychron の説明書で確かめてください）。
4. ブラウザに出る一覧で **「STM32 BOOTLOADER」** を選んで「接続」し、書き込みを始める。
5. 「完了」と出るまで、ケーブルを抜いたりブラウザを閉じたりしない。終わるとキーボードは自動で立ち上がります。

### 3. キー配置を元に戻す

1. 初期化する：K4 Max は **Fn + J + Z**、Q0 Max は **Fn + 1 + 9**（テンキーの 1 と 9）を **3秒以上** 押し続ける（ライトが点滅します）。書き込み直後の設定を整えるためです。
2. Launcher でもう一度「Connect」してキーボードを選ぶ。
3. 「Keymap」の画面で **読み込み（Import / Load）** を選び、1. で保存した `.json` を選ぶ。マクロも同じように戻す。
4. いくつかのキーを押して、元のとおりに動くか確かめる。

### 4. 2.4GHz でつなぎ直す

1. 切り替えスイッチを **2.4G** にする。
2. ふだんはそのまま受信機とつながります。つながらないときは、受信機を挿した状態で **Fn + 4**（Q0 Max は **Fn + Backspace**）を2秒以上押し続けて、つなぎ直す。
3. 下の「届いているか確かめる」で確認する。

## 届いているか確かめる（Windows）

`keychron_battery/kc_battery_check.ps1` を使います。Windows に最初から入っている PowerShell だけで動きます（ほかのアプリは要りません）。

1. このファイルを PC の好きなフォルダ（例：ダウンロード）に置く。
2. スタートメニューで「PowerShell」を開き、そのフォルダへ移って次を実行する：

```powershell
cd $HOME\Downloads
powershell -ExecutionPolicy Bypass -File .\kc_battery_check.ps1
```

3. 30秒のあいだ待ち、届いた報告を表示します。成功すると、次のように約2秒ごとに出ます：

```
12:34:56  Keychron Link (2.4GHz 受信機): 残量 85%  電圧 3987 mV  電池で動作  つなぎ方 2.4GHz  機種 id 3 (K4 Max)
```

- 待つ時間を変えるとき：`-Seconds 60` を後ろに付ける。
- 受信機（Keychron Link）の raw HID を読み取り専用で開き、届いた報告を表示するだけです。受信機にもキーボードにも何も送りません。ケーブルでつないだキーボードは見ません。
- キーボードが眠っている（しばらく触っていない）ときは届きません。キーを1つ押してから試してください。
- 1つの受信機に2台をつないでいる場合は、「機種 id」で K4 Max（3）か Q0 Max（4）かを見分けられます。

## 純正のファームウェアに戻す

1. 上の「1. 今のキー配置を保存する」と同じように、キー配置を書き出しておく。
2. Launcher の「Firmware」の画面で、**公式のファームウェアの更新（Update）** を選ぶ（手元のファイルは選ばない）。最新の純正ファームウェアが書き込まれます。
3. 書き込みの状態にする手順・「STM32 BOOTLOADER」を選ぶ手順は、上の「2. ファームウェアを書き込む」と同じです。
4. 終わったら上の「3. キー配置を元に戻す」と同じように初期化し、キー配置を読み込んで戻す。

Launcher で公式の更新が「最新です」などと出て書き込めないときは、Keychron のサイトの「K4 Max（または Q0 Max）のファームウェア」から純正の `.bin` をダウンロードし、「2. ファームウェアを書き込む」でそのファイルを選んでください。

## 元にしたもの

- ブランチ：このリポジトリ（Keychron/qmk_firmware のフォーク）の `2025q3`、コミット `57e682caa0`（2026-10-30「Add Keychron C3 Pro ANSI/ISO/JIS」）
- K4 Max の版：ANSI 1.1.1 / ISO・JIS 1.0.0、Q0 Max の版：1.1.1（各 `keyboard.json` の `device_version`。変えていません）

## 変えたファイル

| ファイル | 中身 |
|---|---|
| `keyboards/keychron/common/keychron_raw_hid.c` / `.h` | `0xA4` の返事、2.4GHz で送る `kc_battery_push()`、`FEATURE_BATTERY` の印 |
| `keyboards/keychron/common/wireless/battery.c` / `.h` | 充電の状態を返す `battery_get_charging_state()`（電池の測り方は純正のまま） |
| `keyboards/keychron/k4_max/k4_max.c`・`q0_max/q0_max.c` | 2.4GHz でつながっている間、2秒ごとに送る |
| `keyboards/keychron/k4_max/config.h`・`q0_max/config.h` | 機種 id（K4 Max = 3、Q0 Max = 4） |

共通の部分（`common/`）は、有志の実装から「ケーブルのときも電圧を測る」変更を除いたものです（報告の形は同じ）。ほかの機種の動きは変わりません（`0xA4` に返事をするようになるだけで、自分から送るのは K4 Max と Q0 Max だけです）。

## ライセンス

QMK Firmware と同じ GPLv2 以降です。Keychron とは関係のない、個人で作ったものです。書き込みは自分の責任で行ってください（純正には上の手順でいつでも戻せます）。
