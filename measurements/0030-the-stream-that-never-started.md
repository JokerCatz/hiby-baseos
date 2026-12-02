# 0030 - The stream that never started

2026-09-21. Why every counter in the player said it was playing and nothing ever came out of the
headphones. This is the measurement that should have been taken on the first day.

## What was believed

That the audio path worked. `--audiotest` opened the device, wrote frames and closed cleanly.
`--playtest` moved the position. `hwtest` reported `wrote 88200 frames (2000 ms), 0 refused`. Every
layer we had built agreed. Nothing was heard, and the only sounds ever reported - pops on routes 1
and 2 - were route-switch transients, not audio.

It was first treated as a volume problem, then as a clocking problem.

## What was measured

### 1. Write counts are not evidence

`strace` on the device decodes the ALSA ioctls, which is the fastest way to see what a stream is
really doing:

    ioctl(3, SNDRV_PCM_IOCTL_WRITEI_FRAMES, ...) = 0
    ioctl(3, SNDRV_PCM_IOCTL_WRITEI_FRAMES, ...) = 0

Every write succeeded. Meanwhile, reading the stream's own state (`pcm_state`, which tinyalsa
implements but does not declare in the header we vendored):

    period 512:   state=OPEN -> write returns 0 -> state=XRUN -> XRUN -> XRUN -> XRUN ...
    period 1024:  state=OPEN -> write returns 0 -> state=RUNNING -> RUNNING ...

A stream in XRUN accepts writes, returns success, and throws the samples away.

### 2. The driver lies about the period, and we believed it twice

`aplay --dump-hw-params` is the only place the real constraint is visible:

    PERIOD_SIZE:  [512 262144]        <- what we read
    PERIOD_BYTES: [4096 2097152]      <- what actually binds
    PERIODS:      [4 512]
    BUFFER_SIZE:  [2048 1048576]

4096 bytes of stereo 16-bit is **1024 frames**, so a 512-frame period is out of range. tinyalsa asks
for an exact period and never reads back what it got. The driver accepted 512 and quietly used 1024:

    asked 512 x 16   ->   driver gave 1024 x 16

### 3. The two facts combined into a permanent XRUN

`stop_threshold` was computed as `period x count` **from the request**: 512 x 16 = 8192. The buffer the
driver actually allocated was 1024 x 16 = 16384 frames. ALSA declares XRUN as soon as the free space
reaches `stop_threshold`, and a freshly prepared stream has the whole buffer free - 16384, already past
8192. So the stream entered XRUN on the very first write and never left.

Anything derived from a requested period has to be derived from the granted one instead.

### 4. Period 4096 was a different way to lose

The period was 4096 frames for most of the project, chosen to save power - "eleven wakes a second
instead of a hundred". That is legal by PERIOD_BYTES, and it fails differently: the stream accepts
exactly one buffer and then every write returns EIO.

    period 512  x 16   wrote 44100 frames, 0 refused   (XRUN throughout - nothing played)
    period 1024 x 4    wrote  4096 frames, 1 refused
    period 4096 x 4    wrote 16384 frames, 1 refused   <- the "frozen at 0.368 s" symptom

0.368 s is 16384 frames at 44.1 kHz: one buffer, exactly.

The stock player writes about every 10 ms (measurement 0008). That was read as a latency choice. It is
not; it is close to the only period this hardware takes.

### 5. Throughput looked like a clock fault and was not

Timing the write loop gave a beautifully consistent set of wrong numbers:

    asked 8000 -> 7978 frames/s      asked 44100 -> 14700 frames/s  (= rate / 3)
    asked 16000 -> 15931 frames/s    asked 48000 -> 15926 frames/s  (= rate / 3)
    asked 32000 -> 15938 frames/s

This says "the DAC is clocked at about 16 kHz however fast you ask", and time went into the
clock registers on the strength of it. It was an artifact: a stream in XRUN drains at whatever rate the
re-prepare path allows, and the numbers are as meaningful as a stopped clock's.

### 6. The oracle

Two things cannot be talked into agreeing with a broken stream:

- **`/proc/interrupts`** - the `pdma` lines. No periods delivered, no interrupts. Zero during every
  one of our runs.
- **the AIC's transmit FIFO** at `0x10079014`, read with `devmem`. While stock plays it moves
  continuously (0x2500, 0x3f00, 0x4000); while ours "played" it sat at 0x0028 and never changed.

Both are now built into `hwtest`'s Audio out page, because the person who can hear the result is
holding the device, not sitting at the host.

## Stock, as the control

Booting into the stock player (`config.ini`: `default = stock`, which baselaunch already honours) and
attaching `strace -f -p` gives its whole sequence:

    open("/dev/snd/controlC0", O_RDWR)
    ... SNDRV_CTL_IOCTL_ELEM_WRITE x3
    open("/dev/snd/pcmC0D0p", O_RDWR)
    SNDRV_PCM_IOCTL_INFO
    SNDRV_PCM_IOCTL_HW_PARAMS
    SNDRV_PCM_IOCTL_SW_PARAMS
    SNDRV_PCM_IOCTL_SYNC_PTR
    SNDRV_PCM_IOCTL_HW_REFINE
    SNDRV_PCM_IOCTL_PREPARE
    SNDRV_PCM_IOCTL_WRITEI_FRAMES x1288

Plain read/write, no mmap, no explicit START - the same shape as ours. The mixer state while it plays
is identical to ours, control for control. It holds `/dev/snd/pcmC0D0p` open permanently and sits at
48000 Hz between tracks, which is why we sometimes met EBUSY.

## The second fault, underneath the first

Fixing the period made the *test tools* audible and the player still silent, which was slow to solve
because every number that could be compared between them was identical: route 2, 44100 Hz, the
same mixer state control for control, the same delivered DMA periods, the same software scale, and -
once a peak meter was added to `audio_write` - the same peak sample level, 3330/32767 against
3400/32767. Two programs, the same engine, the same samples, the same hardware settings, one audible
and one not.

The difference was a single line the player had never run:

    hal_audio_enable(true);

Every command-line tool called it. The player did not. Its only effect is to let `hal_set_volume()`
write `Left/Right Playback Volume`, and **the write is what connects the analogue output** - the same
behaviour as `Output Port Switch`, which measurements/0009 had already written down.

It stayed hidden because those two controls **always read back 0**, whatever is written to them
(measurements/0010, now corrected). Our conclusion that they were inert came from watching a mixer
change log that could not, even in principle, show them moving.

The question of when the player would call that `audio(true)` function was raised twice, and answered
with reasons why it could not matter, before the two paths were simply made identical.

## Faults found on the way, each of which hid the next

- **`hwtest` set the player's volume to 0** when a test tone stopped, and never restored it. So the
  test page made a sound and the player afterwards did not, which looked like two different faults.
- **Only one of three key devices was opened.** `BASEOS_INPUT_KEYS` names one node and the discovery
  loop treated it as a replacement for scanning rather than an addition, so the volume keys - on
  `event2` - were never read. The log said `1 key device(s)` from the beginning. CLAUDE.md had said
  "keys live on three nodes, bind by key code, not by node" since the first week.
- **`hal_poll()` re-derived the UI volume from `Left Playback Volume` once a second.** That control
  reads 0 for ever, so the volume was reset to zero every second; the keys stepped from it, so
  volume-up produced 1, then 0, then 1. As seen on the device, volume-up bounced between 1 and 2 and
  never passed 3.
- **There was no volume indicator at all**, so none of the above was visible from the device; one
  could not even tell whether the volume keys did anything. A two-second overlay would have caught the
  previous two items immediately.
- **The default volume was 20**, a scale of 479/10000 - about -26 dB - which is audible as a test tone
  and very nearly silent as music. Now 30.

## Incidental findings

- Route 4 is **S/PDIF over the USB-C SBU pins**, not "idle". Confirmed independently by the
  hiby-modding community's `OUTPUT_MODES.md`, which also confirms 1 = lineout, 2 = 3.5 mm headset,
  3 = 4.4 mm balanced. Our measured table was right.
- `/proc/asound` does not exist on this kernel (`CONFIG_SND_PROC_FS` off), so the usual
  `pcm0p/sub0/status` and `hw_params` files are not available. `strace`, `aplay --dump-hw-params`,
  `/proc/interrupts` and `devmem` are what there is.
- `strace` and `aplay` are both present on the device and both decode ALSA properly.
- `/dev/sa_hgl_dma` wants 6 MiB of physically contiguous memory (`sahd_hgl_mem_size`) and cannot get
  it once the system has been up for a while, which is why the stock player refuses to start by hand.
- `hiby_player` holds the PCM open, so it has to be stopped before any of this can be measured.

## Rules this leaves behind

1. A write count is not evidence that a sample was played. Only delivered periods are.
2. Never derive a threshold from a parameter you requested. Read back what the driver granted.
3. When a measurement says the hardware is behaving impossibly, suspect the measurement.
