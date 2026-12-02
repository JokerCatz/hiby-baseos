# 原廠韌體盤點摘要（中文）

> 這份原本是 `hiby_probe` 獨立工具的 README，工具本身已併入 `hiby-baseos/tools/probe/`。
> 保留在這裡是因為下面的量測矩陣與靜態分析結論是中文版；英文完整版見 `hiby-baseos/docs/STOCK_FIRMWARE.md`。

目的：在砍掉 `hiby_player` 之前，量測原廠韌體實際碰了哪些硬體介面，作為自製播放器的接手清單。
全部**唯讀**：不寫 sysfs、不殺行程、不改設定。

## 使用（在接實機的電腦上，Claude CLI 或手動皆可）

前置：R3 Pro II 插 SD 卡；裝置上的 ADB 已可用；電腦裝好 `adb`。（原廠 1.4 上「設定 → 關於 → 點 10 下」**不會**啟動 ADB，見 [measurements/0001](../measurements/0001-baseline.md)。）

```bash
hiby-baseos/tools/probe/host/hprobe.sh check                   # 確認連線與機型
hiby-baseos/tools/probe/host/hprobe.sh snapshot baseline       # 基準快照
# 在原廠 UI 改一個設定，再拍一次，然後比對：
hiby-baseos/tools/probe/host/hprobe.sh snapshot out_balance    # 例：插 4.4mm
hiby-baseos/tools/probe/host/hprobe.sh diff baseline out_balance
hiby-baseos/tools/probe/host/hprobe.sh watch 60                # 60 秒內操作 UI（切歌、切取樣率、切增益），只記錄變化
hiby-baseos/tools/probe/host/hprobe.sh trace 30                # strace 原廠播放器 30 秒
hiby-baseos/tools/probe/host/hprobe.sh input 20                # 錄按鍵/觸控事件
```

結果在 `hiby-baseos/measurements/results/`。裝置端寫在 `/usr/data/mnt/sd_0/hiby_probe/`。

## 建議量測矩陣

每個情境各拍一張 snapshot，並對「切換瞬間」跑 watch：

| 類別 | 情境 |
|---|---|
| 輸出 | 無插頭 / 3.5mm / 4.4mm / Line Out / USB-C S/PDIF |
| 取樣率 | 44.1k、48k、96k、192k、384k（同一輸出，連續切歌時 watch） |
| DSD | DSF DSD64/128/256，原廠設定 Native vs DoP 各一次 |
| 增益 | 低 / 高增益；DSD 增益 |
| 數位濾波 | 每個濾波選項 |
| 藍牙 | 關 / 開 / 連線 LDAC / aptX / UAT / AAC |
| USB | 大容量儲存 / USB DAC / 充電 |
| 電源 | 螢幕關 / 休眠喚醒後 |

## 靜態分析結論（v1.4 原廠韌體，撰寫當時尚未實機驗證）

> 之後的實測推翻了其中幾點：codec 的 `reg_val` 等屬性是**唯寫**的，無法用來讀暫存器；本機沒有 `hm100` 節點
> （見 [measurements/0001](../measurements/0001-baseline.md)）。以 `measurements/` 為準。

**系統**
- MIPS32r2、glibc 2.22、Linux 4.4.94、BusyBox init。自製程式用 mipsel glibc 工具鏈（open_hiby_player 的 Makefile 已處理）。
- 開機順序：`S11module_driver_default`（insmod 全部驅動）→ `S21` 掛 userdata → `S30dbus` → `S50sys_server` → `S80_bt_init` → `S92_03_start_music_player`。
- **`/usr/bin/hiby_player.sh` 在 `hiby_player` 結束後會 `reboot`**。所以要先 `killall hiby_player.sh` 再殺 player，否則會重開。
- 裝置上已有 `strace`、`getevent`、`fbset`、`i2cdump`、`devmem`，不用自己交叉編譯除錯工具。

**音訊（全在 kernel，user space 只要走 ALSA）**
- 驅動：`codec_cs43198_dual.ko`（I²C bus 3）、`x1600_hiby_r3proii_sound_card.ko`、`sa_sound_hbc3000.ko`（時脈/DSD 輔助晶片，韌體經 SPI 載入）、`sa_sound_switch.ko`（插孔偵測，4.4mm 用 GPIO PC24）。
- 已知 ALSA controls：`Output Port Switch`、`Balance Lineout En`、`Left/Right Playback Volume`、`Digital Filter`、`Soft Mute`、`Mute Output`。
- Codec 驅動有 sysfs `reg_val` / `write_reg_val` / `write_lr_flag`，可直接讀 CS43198 暫存器。這就是驗證用的量測通道。
- DSD：播放器內有 DoP 與 Native 兩條路徑（`DOP_EN`、`AnalogDsdDop`、`DSDGain`），kernel 端有 `cs43198_set_dsd_en`、`dsd_i2s_table_cs43198`。實際 PCM 格式要看 trace/hw_params。
- 其他：`/sys/devices/platform/hm100/{filter_path,osr_bypass}`（疑似數位濾波/超取樣）、`/dev/sa-config`（ioctl 設定裝置）、`/dev/sa_hgl_dma`。

**藍牙：原廠就是 BlueZ + BlueALSA，可直接沿用**
- `bt_init` 在開機時已經做完：載入 BCM4343A1 韌體（`brcm_patchram_plus` 走 `/dev/ttyS0`）、`bluetoothd`、`bt-agent`、`bluealsa -p a2dp-source`。這些都**不依賴** `hiby_player`。
- BlueZ 5.54、BlueALSA 4.1.1，編碼器：SBC、AAC（fdk-aac）、aptX、aptX HD、LDAC，另含 **UAT**（HiBy 改過的 BlueALSA）。沿用同一個 daemon 就有機會連 UAT 都能用，待實測。
- 播放到藍牙：ALSA 裝置 `bluealsa`（`/usr/data/alsa.conf` 已有 `bt_alsa_sink` 範本）；控制用 `bluealsa-cli codec|volume`。
- 接收模式（手機 → DAP）需要另外以 `-p a2dp-sink` 啟動 bluealsa，原廠預設沒開。

**砍掉 hiby_player 後要自己接手的**
| 功能 | 原廠做法 | 接手方式 |
|---|---|---|
| ADB | player 呼叫 `/usr/bin/adbon`、`adboff` | 開機腳本直接呼叫 `adbon`，避免鎖死 |
| USB 大容量儲存 | `usb_dev_mass_storage.sh start/stop`、`usb_storage_init.sh` | 照呼叫 |
| USB DAC | `uac_device_config.sh` + `/dev/uac_sa` | 之後再做 |
| 休眠 | `bt_suspend` → `echo mem > /sys/power/state` → `bt_resume` | 照做 |
| 背光 | `/sys/class/backlight/backlight_pwm0/brightness` | 已有（open_hiby_player） |
| 充電限流 | `/sys/class/power_supply/{usb,mp2731-charger}/...` | 快照確認預設值 |
| SD 掛載、Wi-Fi、藍牙配對 | `sys_server` 常駐（socket `/var/run/sys_server`） | **不用殺**，可保留或改呼叫 `bt-device` 等工具 |
| 關機/重開 | `poweroff` / `reboot` | 照呼叫 |
| Recovery | `bootmode.sh Recovery` | 設定頁可選 |
