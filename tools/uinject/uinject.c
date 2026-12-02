/* uinject - press a key on the R3 Pro II without a finger.
 *
 * For measuring what a player *does* rather than what it is: "what happens on a long power press" is
 * not answerable by reading code, and this device is usually on the other end of a USB cable.
 *
 * It creates a virtual input device through /dev/uinput and emits one key press. The catch worth
 * knowing: a program that opened /dev/input/event* at startup will not see a node that appears
 * afterwards, so the virtual device has to exist **before** the program under test is started.
 * --hold keeps it alive for that.
 *
 *   mipsel-linux-gcc -static -Os -o uinject uinject.c
 *   uinject --hold 40 --delay 20 power      # device now, key at +20 s, gone at +40 s
 *
 * What it cannot do is wake a suspended machine: userspace is frozen, so there is nothing to inject
 * with. That question needs a real finger (hiby-baseos/measurements/0027).
 */
#include <fcntl.h>
#include <sys/ioctl.h>
#include <linux/uinput.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static const struct { const char *name; int code; } KEYS[] = {
    { "power",     KEY_POWER },
    { "play",      KEY_PLAYPAUSE },
    { "next",      KEY_NEXTSONG },
    { "prev",      KEY_PREVIOUSSONG },
    { "volup",     KEY_VOLUMEUP },
    { "voldown",   KEY_VOLUMEDOWN },
};

static void emit(int fd, int type, int code, int val)
{
    struct input_event e;
    memset(&e, 0, sizeof e);
    e.type = (unsigned short)type;
    e.code = (unsigned short)code;
    e.value = val;
    if (write(fd, &e, sizeof e) != (ssize_t)sizeof e) perror("write");
}

static void nap_ms(long ms)
{
    struct timespec ts = { ms / 1000, (ms % 1000) * 1000000L };
    nanosleep(&ts, NULL);
}

int main(int argc, char **argv)
{
    const char *key = NULL, *watch = NULL;
    long delay_s = 0, hold_s = 5, press_ms = 120;

    for (int i = 1; i < argc; i++) {
        if (!strcmp(argv[i], "--watch") && i + 1 < argc) watch = argv[++i];
        else if (!strcmp(argv[i], "--delay") && i + 1 < argc) delay_s = atol(argv[++i]);
        else if (!strcmp(argv[i], "--hold") && i + 1 < argc) hold_s = atol(argv[++i]);
        else if (!strcmp(argv[i], "--press") && i + 1 < argc) press_ms = atol(argv[++i]);
        else key = argv[i];
    }
    if (!key) {
        fprintf(stderr, "usage: %s [--delay S] [--hold S] [--press MS] <key>\nkeys:", argv[0]);
        for (size_t i = 0; i < sizeof KEYS / sizeof KEYS[0]; i++) fprintf(stderr, " %s", KEYS[i].name);
        fprintf(stderr, "\n");
        return 2;
    }

    int code = -1;
    for (size_t i = 0; i < sizeof KEYS / sizeof KEYS[0]; i++)
        if (!strcmp(key, KEYS[i].name)) code = KEYS[i].code;
    if (code < 0) { fprintf(stderr, "unknown key: %s\n", key); return 2; }

    int fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK);
    if (fd < 0) { perror("open /dev/uinput"); return 1; }

    ioctl(fd, UI_SET_EVBIT, EV_KEY);
    for (size_t i = 0; i < sizeof KEYS / sizeof KEYS[0]; i++) ioctl(fd, UI_SET_KEYBIT, KEYS[i].code);

    struct uinput_user_dev dev;
    memset(&dev, 0, sizeof dev);
    snprintf(dev.name, UINPUT_MAX_NAME_SIZE, "uinject");
    dev.id.bustype = BUS_VIRTUAL;
    dev.id.vendor = 1;
    dev.id.product = 1;
    dev.id.version = 1;
    if (write(fd, &dev, sizeof dev) != (ssize_t)sizeof dev) { perror("write dev"); return 1; }
    if (ioctl(fd, UI_DEV_CREATE) < 0) { perror("UI_DEV_CREATE"); return 1; }

    if (watch) {
        /* On demand. The virtual device has to exist before the program under test starts, but the
         * press usually needs to happen much later and at a moment chosen from outside - after a
         * resume, say. So it sits here until a file appears, presses, and removes it.
         *
         * A file rather than a signal because the thing doing the asking is a fresh adb shell each
         * time, which has no idea what pid this is. */
        printf("virtual device up; pressing '%s' whenever %s appears (for %ld s)\n", key, watch, hold_s);
        fflush(stdout);
        for (long waited = 0; waited < hold_s * 10; waited++) {
            if (access(watch, F_OK) == 0) {
                remove(watch);
                emit(fd, EV_KEY, code, 1);
                emit(fd, EV_SYN, SYN_REPORT, 0);
                nap_ms(press_ms);
                emit(fd, EV_KEY, code, 0);
                emit(fd, EV_SYN, SYN_REPORT, 0);
                printf("pressed %s\n", key);
                fflush(stdout);
            }
            nap_ms(100);
        }
        ioctl(fd, UI_DEV_DESTROY);
        close(fd);
        return 0;
    }

    printf("virtual device up; key '%s' in %ld s, device goes away at %ld s\n", key, delay_s, hold_s);
    fflush(stdout);

    nap_ms(delay_s * 1000);

    emit(fd, EV_KEY, code, 1);
    emit(fd, EV_SYN, SYN_REPORT, 0);
    printf("%s down\n", key);
    fflush(stdout);

    nap_ms(press_ms);

    emit(fd, EV_KEY, code, 0);
    emit(fd, EV_SYN, SYN_REPORT, 0);
    printf("%s up after %ld ms\n", key, press_ms);
    fflush(stdout);

    long left = hold_s - delay_s - press_ms / 1000;
    if (left > 0) nap_ms(left * 1000);

    ioctl(fd, UI_DEV_DESTROY);
    close(fd);
    return 0;
}
