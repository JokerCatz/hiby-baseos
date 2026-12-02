/* wdreset - reboot an R3 Pro II that will not reboot.
 *
 * `adb reboot`, `/sbin/reboot`, `reboot -f` and a direct `reboot(RB_AUTOBOOT)` syscall have all been
 * observed to return and do nothing on this device (docs/SAFETY_AND_RECOVERY.md). The watchdog is
 * hardware and has no opinion: arm it, stop feeding it, and the board resets.
 *
 *   mipsel-linux-gcc -static -Os -o wdreset wdreset.c
 *   adb push wdreset /usr/data/mnt/sd_0/hsh/ && adb shell '/usr/data/mnt/sd_0/hsh/wdreset'
 *
 * It comes back with ADB in under 30 s and the exFAT card mounted clean. The descriptor is held open
 * deliberately: a driver built without NOWAYOUT would stop the timer if it were closed.
 */
#include <fcntl.h>
#include <linux/watchdog.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <unistd.h>

int main(int argc, char **argv)
{
    int timeout = argc > 1 ? atoi(argv[1]) : 3;
    if (timeout < 1) timeout = 1;

    sync();                      /* the card is mounted; give it the chance to be consistent */

    int fd = open("/dev/watchdog", O_WRONLY);
    if (fd < 0) { perror("open /dev/watchdog"); return 1; }

    if (ioctl(fd, WDIOC_SETTIMEOUT, &timeout) != 0) perror("WDIOC_SETTIMEOUT");
    ioctl(fd, WDIOC_GETTIMEOUT, &timeout);
    printf("watchdog armed for %d s and deliberately not fed; hold on\n", timeout);
    fflush(stdout);

    for (;;) pause();            /* keep the descriptor open and stop petting it */
}
