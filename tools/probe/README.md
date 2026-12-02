# probe

Read-only inventory and tracing for HiBy OS devices. Host wrapper `host/hprobe.sh` pushes `device/probe.sh`
over ADB, runs it, and pulls results into `measurements/results/`.

```bash
tools/probe/host/hprobe.sh check
tools/probe/host/hprobe.sh snapshot baseline
tools/probe/host/hprobe.sh watch 60        # operate the stock UI meanwhile
tools/probe/host/hprobe.sh trace 30
tools/probe/host/hprobe.sh input 20
tools/probe/host/hprobe.sh diff baseline other
```

`probe.sh` never writes to sysfs/proc/dev and never kills processes. It uses only tools present in the stock
firmware (busybox, amixer, strace, getevent, fbset, bluealsa-cli, bt-*). See docs/MEASUREMENT_PLAN.md.
