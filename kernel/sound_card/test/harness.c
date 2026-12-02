/* SPDX-License-Identifier: GPL-2.0
 *
 * Runs a sound card module's own machine code as a user program, with every kernel and hardware
 * function it imports replaced by one that writes down the call. Linked once with the vendor's
 * x1600_hiby_r3proii_sound_card.ko and once with the rewrite; the two outputs are compared. It
 * touches no hardware. Needs a MIPS to run on (the player is one). See compare.sh.
 */
typedef unsigned int u32;

static long sys3(long n, long a, long b, long c)
{
    register long v0 __asm__("$2") = n, a0 __asm__("$4") = a, a1 __asm__("$5") = b, a2 __asm__("$6") = c;
    register long a3 __asm__("$7");
    __asm__ volatile("syscall" : "+r"(v0), "=r"(a3) : "r"(a0), "r"(a1), "r"(a2)
                     : "$1", "$3", "$8", "$9", "$10", "$11", "$12", "$13", "$14", "$15", "$24", "$25", "hi", "lo", "memory");
    return v0;
}

static char out[4096];
static int used;
static void flush(void) { if (used) sys3(4004, 1, (long)out, used); used = 0; }
static void ch(char c) { out[used++] = c; if (used == sizeof out || c == '\n') flush(); }
static void str(const char *s) { while (*s) ch(*s++); }
static void num(int v)
{
    char d[12]; int n = 0; u32 u = v < 0 ? (ch('-'), -(u32)v) : (u32)v;
    do { d[n++] = (char)('0' + u % 10); u /= 10; } while (u);
    while (n) ch(d[--n]);
}

/* Delays that follow one another are one delay: mdelay() is a loop of __udelay() in a module. */
static u32 waited, slept;
static void delays(void)
{
    if (waited) { str("  busy-wait "); num((int)waited); str(" us\n"); waited = 0; }
    if (slept) { str("  sleep "); num((int)slept); str(" ms\n"); slept = 0; }
}
static void say(const char *name, int n, int a, int b, int c)
{
    delays();
    str("  "); str(name);
    if (n > 0) { ch(' '); num(a); }
    if (n > 1) { ch(' '); num(b); }
    if (n > 2) { ch(' '); num(c); }
    ch('\n');
}

void __udelay(u32 us) { if (slept) delays(); waited += us; }
void msleep(u32 ms) { if (waited) delays(); slept += ms; }
int printk(const char *fmt, ...) { (void)fmt; return 0; }

int hbc3000_enable(void) { say("hbc3000_enable", 0, 0, 0, 0); return 0; }
int hbc3000_disable(void) { say("hbc3000_disable", 0, 0, 0, 0); return 0; }
int hbc3000_start(void) { say("hbc3000_start", 0, 0, 0, 0); return 0; }
int hbc3000_stop(void) { say("hbc3000_stop", 0, 0, 0, 0); return 0; }
int hbc3000_set_codec_type(int t) { say("hbc3000_set_codec_type", 1, t, 0, 0); return 0; }
int hbc3000_set_gpo(int g, int v) { say("hbc3000_set_gpo", 2, g, v, 0); return 0; }
int hbc3000_set_power_down(int x, int d) { say("hbc3000_set_power_down", 2, x, d, 0); return 0; }
int hbc3000_set_samplerate(int r, int m) { say("hbc3000_set_samplerate", 2, r, m, 0); return 0; }
int hbc3000_set_spdif_mode(int s) { say("hbc3000_set_spdif_mode", 1, s, 0, 0); return 0; }
void cs43198_set_dsd_en(int e) { say("cs43198_set_dsd_en", 1, e, 0, 0); }

static void (*trig_start)(void *), (*trig_stop)(void *);
void aic_slave_trigger(void (*a)(void *), void (*b)(void *))
{
    say("aic_slave_trigger", 2, a != 0, b != 0, 0);
    trig_start = a; trig_stop = b;
}

/* gpio_set_value() is inline: gpio_to_desc() and then the raw call. */
void *gpio_to_desc(u32 gpio) { return (void *)(gpio + 0x1000); }
static int pin(void *desc) { return (int)((u32)desc - 0x1000); }
int gpio_request(u32 gpio, const char *label) { (void)label; say("gpio_request", 1, (int)gpio, 0, 0); return 0; }
void gpio_free(u32 gpio) { say("gpio_free", 1, (int)gpio, 0, 0); }
int gpiod_direction_output_raw(void *d, int v) { say("gpio_output", 2, pin(d), v, 0); return 0; }
void gpiod_set_raw_value(void *d, int v) { say("gpio_set", 2, pin(d), v, 0); }

int snd_soc_dai_set_fmt(void *dai, u32 fmt) { (void)dai; say("set_fmt", 1, (int)fmt, 0, 0); return 0; }
int snd_soc_dai_set_sysclk(void *dai, int id, u32 f, int dir) { (void)dai; say("set_sysclk", 3, id, (int)f, dir); return 0; }
static void *card;
int snd_soc_register_card(void *c) { card = c; say("register_card", 0, 0, 0, 0); return 0; }
int snd_soc_unregister_card(void *c) { (void)c; say("unregister_card", 0, 0, 0, 0); return 0; }
int snd_soc_info_volsw(void) { return 0; }
char snd_soc_pm_ops[256];
int platform_device_register(void *d) { (void)d; say("platform_device_register", 0, 0, 0, 0); return 0; }
void platform_device_unregister(void *d) { (void)d; }
int __platform_driver_register(void *d, void *o) { (void)d; (void)o; say("platform_driver_register", 0, 0, 0, 0); return 0; }
void platform_driver_unregister(void *d) { (void)d; }
void init_timer_key(void) { }
static char wq[64];
void *__alloc_workqueue_key(void) { return wq; }
void destroy_workqueue(void *w) { (void)w; }
int queue_delayed_work_on(int cpu, void *w, void *work, u32 delay) { (void)cpu; (void)w; (void)work; say("queue_work after jiffies", 1, (int)delay, 0, 0); return 1; }
int cancel_delayed_work_sync(void *work) { (void)work; say("cancel_work", 0, 0, 0, 0); return 0; }
void delayed_work_timer_fn(void) { }

/* ---- the module's own functions ---- */
extern int codec_board_ot;
int codec_board_ot_get(void *k, void *u);
int codec_board_ot_put(void *k, void *u);
int balance_lineout_en_put(void *k, void *u);
int dop_en_put(void *k, void *u);
int codec_board_i2s_hw_params(void *substream, void *params);
int codec_board_i2s_hw_free(void *substream);
int codec_board_i2s_trigger(void *substream, int cmd);
void snd_card_work_schedule(void *work);
int codec_board_probe(void *pdev);
int codec_board_suspend_pre(void *card) __attribute__((weak));

static u32 kc[64], mc[64], uc[256], pdev[512], sub[256], rtd[256], dai[256], params[256];
#define VALUE_AT (72 / 4)                   /* where a control's value is, as both modules read it */

static void head(const char *what, int n, int a, int b, int c) { delays(); str(what); if (n > 0) { ch(' '); num(a); } if (n > 1) { ch(' '); num(b); } if (n > 2) { ch(' '); num(c); } ch('\n'); }
static void put(int (*f)(void *, void *), int v) { uc[VALUE_AT] = (u32)v; const int r = f(kc, uc); say("-> returns", 1, r, 0, 0); }
static void route_state(void) { uc[VALUE_AT] = 0xdead; codec_board_ot_get(kc, uc); say("-> route reads", 1, codec_board_ot, 0, 0); }

static void run(void)
{
    /* Whichever word is the control's private_value, it leads to an all-zero mixer description. */
    for (unsigned i = 0; i < 64; i++) kc[i] = (u32)mc;
    head("== probe", 0, 0, 0, 0);
    codec_board_probe(pdev);

    for (int bal = 0; bal < 2; bal++)
        for (int from = 0; from < 8; from++)
            for (int to = 0; to < 8; to++) {
                head("== route: lineout_en, from, to", 3, bal, from, to);
                uc[VALUE_AT] = (u32)bal; balance_lineout_en_put(kc, uc);
                codec_board_ot = from;
                put(codec_board_ot_put, to);
                route_state();
            }

    /* A walk, so that state kept besides the route shows. */
    static const int WALK[] = { 4, 4, 2, 2, 1, 4, 3, 3, 4, 0, 4, 2, 0, 3, 2, 4 };
    uc[VALUE_AT] = 0; balance_lineout_en_put(kc, uc);
    codec_board_ot = 0;
    for (unsigned i = 0; i < sizeof WALK / sizeof *WALK; i++) {
        head("== walk to", 1, WALK[i], 0, 0);
        put(codec_board_ot_put, WALK[i]);
        route_state();
    }

    static const int RATES[] = { 32000, 44100, 48000, 88200, 96000, 176400, 192000, 352800, 384000, 705600, 768000 };
    for (unsigned i = 0; i < 256; i++) { sub[i] = (u32)rtd; rtd[i] = (u32)dai; }
    for (int dop = 0; dop < 2; dop++)
        for (unsigned i = 0; i < sizeof RATES / sizeof *RATES; i++) {
            uc[VALUE_AT] = (u32)dop; dop_en_put(kc, uc);
            for (unsigned k = 0; k < 256; k++) params[k] = (u32)RATES[i];
            head("== hw_params: dop, rate", 2, dop, RATES[i], 0);
            say("-> returns", 1, codec_board_i2s_hw_params(sub, params), 0, 0);
            head("== trigger start (aic)", 0, 0, 0, 0);
            if (trig_start) trig_start(0);
            head("== the delayed work", 0, 0, 0, 0);
            snd_card_work_schedule(0);
            head("== trigger stop (aic)", 0, 0, 0, 0);
            if (trig_stop) trig_stop(0);
            head("== hw_free", 0, 0, 0, 0);
            say("-> returns", 1, codec_board_i2s_hw_free(sub), 0, 0);
        }
    for (int cmd = 0; cmd < 8; cmd++) {
        head("== pcm trigger cmd", 1, cmd, 0, 0);
        say("-> returns", 1, codec_board_i2s_trigger(sub, cmd), 0, 0);
    }

    /* Last: only the rewrite has this. */
    if (codec_board_suspend_pre) {
        uc[VALUE_AT] = 0; balance_lineout_en_put(kc, uc);
        codec_board_ot = 0;
        head("== (to 4, then a suspend)", 0, 0, 0, 0);
        put(codec_board_ot_put, 4);
        head("== suspend_pre", 0, 0, 0, 0);
        codec_board_suspend_pre(card);
        route_state();
        head("== the same route written again after it", 0, 0, 0, 0);
        put(codec_board_ot_put, 4);
    }
    delays();
}

void __start(void)
{
    run();
    flush();
    sys3(4001, 0, 0, 0);
}
