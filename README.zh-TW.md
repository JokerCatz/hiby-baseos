# HiBy BaseOS（中文說明）

給 HiBy OS 播放器（X1600E 世代，先做 R3 Pro II）用的**無前端基礎系統**。
概念來自 Anbernic RG XX 的 [BaseOS](https://github.com/pvaibhav/BaseOS)：保留原廠 kernel 與驅動，拿掉原廠介面 `hiby_player`，把所有硬體接好、量測清楚、寫成文件，讓任何人都能在上面蓋自己喜歡的前端。

> **GitHub release 附有映像檔**（`r3proii-baseos-日期.upt`）和 [docs/IMAGE_NOTICE.md](docs/IMAGE_NOTICE.md)、SHA-256。它是 HiBy 韌體改過的版本，仍屬 HiBy 所有，只供個人使用、研究與教育，風險自負，無任何保固；HiBy 或其他權利人提出異議就會下架。刷之前請先讀那份說明。你也可以用社群檔案自行建置。播放器另有 [hiby-shell 的 release](https://github.com/JokerCatz/hiby-shell/releases)，附 TF 卡套件。

## 警告：安裝前請先讀

- **聽力**：DAC 自己的音量暫存器是可用的，參考前端在 3.5 mm 與 4.4 mm 耳機孔就是用它（見 [measurements/0044](measurements/0044-the-dac-volume-works.md)）；它無法讀回，樣本又是滿刻度送進去，所以軟體出錯就可能是最大輸出。原廠在 3.5 mm 超過 **34**、4.4 mm 超過 **28** 時會警告，上限分別鎖在 **55** 與 **43**。BaseOS 本身不限制任何音量，hiby-shell 兩個孔都能開到 100：超過警告音量時只會顯示提示，**不會要求確認**。請從小音量開始，先不要戴上耳機。
- **刷機可能讓機器變磚，本專案不提供任何保固**，風險自負。請先讀 [docs/SAFETY_AND_RECOVERY.md](docs/SAFETY_AND_RECOVERY.md)，手邊保留一份原廠 `.upt`。裡面的救援方法只在一台 R3 Pro II 上試過。
- **ADB 預設開啟**：映像檔每次開機都會啟動它（除非有 `/usr/data/disableadb`）。BaseOS 沒有為它設定任何認證：能用 USB 線接上這台機器的人，就當作能控制它。
- **記憶卡上的程式會在開機時以 root 執行**：`baselaunch` 會執行卡上所選前端的 `launch.sh`；卡上的 `_r3proii/baselaunch` 還能取代 `baselaunch` 本身。能寫入這張卡的人就能在機器上執行任何東西。
- **音訊設定可能讓整台機器停住**：原廠音訊驅動遇到太小的 period 就會如此。在 hiby-shell 裡，`HSH_PERIOD` 變數可能觸發這個問題。
- **本專案與 HiBy 無任何關係**，並非 HiBy 製作、背書或支援。
- **映像檔裡有 HiBy 的韌體**：release 的映像檔是 HiBy 韌體 1.4（經社群版 hiby-mods v1.5）改過的版本，仍屬 HiBy 所有，不在本專案授權範圍內；只供個人使用、研究與教育，風險自負，HiBy 或其他權利人提出異議就會下架。內容、歸屬、自由軟體部分與來源、尚未解決的事項都在 [docs/IMAGE_NOTICE.md](docs/IMAGE_NOTICE.md)。請不要再散布其他韌體檔案（原廠 `.upt`、解開的檔案；`kernel/soc_aic/helper/` 的 `expect.h` 也是，裡面有 HiBy 模組的內容）。本專案不會。

**映像檔的基礎**：[hiby-mods v1.5](https://github.com/hiby-modding/hiby-mods/releases/tag/v1.5) 的發布檔 `r3proii-v1.5-hmod.upt`（SHA-256 `631af685977877f65288e371d49f3b2839681ee4ca4713234f498519e2ab33f2`），是社群以原廠 1.4 做成的版本，本專案的改動加在它上面：`kernel/soc_aic/make_baseos.sh r3proii-v1.5-hmod.upt <修正版 soc_aic.ko> out.upt`。韌體本身不放在這裡。直接用原廠 1.4 打包可以通過建置檢查，但**從未在實機上開機過**。感謝 hiby-mods 專案，打包方式也是參考它的做法。

目前狀態：自 2026-09-21 起在一台 R3 Pro II 上開機使用；2026-11-28 起的映像檔另外換上修正過的音訊驅動 `soc_aic.ko`（見 [kernel/soc_aic](kernel/soc_aic/README.md)，該目錄為 GPL-2.0，其餘為 LGPL-2.1-or-later）。其他同 SoC 的機型沒有試過。

## 起承轉合

### 起：為什麼做
- 社群已經有好幾個播放器（Compás、open_hiby_player、Rockbox），但**每個都在重做同一批最難的硬體細節**：輸出切換、插孔偵測、音量與增益表、DSD、藍牙、休眠、USB 模式、ADB。
- 每個人想要的介面口味不同，但底層應該只需要做對一次。
- 目標：一個「硬體全接好、沒有介面」的基礎，加上一份清楚的前端約定。

### 承：一開始從靜態分析知道的（之後的實測結果見 measurements/）
- 原廠是 BusyBox init + Linux 4.4.94 + 一堆 `.ko` 驅動。音訊、DSD 時脈、插孔偵測**全在 kernel**，user space 只要走 ALSA。
- 原廠播放器從 `/usr/bin/hiby_player.sh` 啟動，而它結束時會 `reboot`。社群 Rockbox 版只改了 4 個檔，其中 `hiby_player.sh` 換成自己的開機選單。**這個檔就是我們的入口**。
- 藍牙堆疊（BlueZ 5.54 + BlueALSA 4.1.1，含 LDAC、aptX HD、UAT）由開機腳本啟動，不依賴原廠播放器。
- 音量與增益：`/usr/resource/ot_devices.json` 內有三組 101 階音量表（HDB/MDB/LDB）；增益其實是「最大音量上限」不同。類比輸出的 DSD 一律走 DoP。
- 安全值：`config.json` 有 3.5mm 與 4.4mm 的音量警告與上限，前端必須沿用。
- 細節見 [docs/STOCK_FIRMWARE.md](docs/STOCK_FIRMWARE.md)。

### 轉：必須實機量測才能定案的
- 各種輸出、取樣率、DSD、增益、藍牙情境下，ALSA 控制項與 codec 暫存器實際怎麼變。
- 很多已經量過（輸出切換、插孔、休眠喚醒、藍牙播放、取樣率上限等），記錄在 [measurements/](measurements/)；還沒量的包括 DSD／DoP、USB 模式切換、藍牙接收模式、每次充電的使用時數等，見 [docs/ROADMAP.md](docs/ROADMAP.md) 與 [docs/OPEN_QUESTIONS.md](docs/OPEN_QUESTIONS.md)。
- 量測方法在 [docs/MEASUREMENT_PLAN.md](docs/MEASUREMENT_PLAN.md)，工具在 `tools/probe/`。
- **這一步沒有實機做不了**，也是本專案最有價值的產出。

### 合：做出什麼
1. **baselaunch**（已完成，在用）：取代 `hiby_player.sh`，依設定啟動 SD 卡上的前端；失敗就退回救援模式（開啟 ADB 並執行原廠播放器）。
2. **hibyctl**（**尚未撰寫**）：原本規劃的命令列 + C 函式庫 + socket；目前硬體規則寫在 hiby-shell 的 `hal.c`。
3. **前端約定**（草案）：任何前端照著 [docs/FRONTEND_CONTRACT.md](docs/FRONTEND_CONTRACT.md) 打包就能安裝、切換；其中提到 `hibyctl` 的部分目前不適用。
4. 文件與量測資料全部公開，讓其他人和 AI 可以接著做。

## 給本機 Claude CLI 的交接
請先讀 [CLAUDE.md](CLAUDE.md)，再看 [docs/ROADMAP.md](docs/ROADMAP.md) 目前的狀態。
