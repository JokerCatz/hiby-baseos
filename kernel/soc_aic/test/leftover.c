// SPDX-License-Identifier: GPL-2.0
/*
 * leftover -- is what one stream left in the playback buffer still there for the next?
 *
 *   leftover fill|peek [period_frames periods]        (24 bit in 32, stereo, 96 kHz, hw:0,0)
 *
 * fill marks every word of the mapped buffer; peek counts the marks a new open finds. **Neither starts
 * the stream**, so nothing is played. The caller must have an output route other than 0 set: opening
 * with it at 0 reboots the device (hiby-baseos/CLAUDE.md, rule 4b).
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <tinyalsa/asoundlib.h>

#define MARK 0x00005a5au

int main(int argc, char **argv)
{
    const int fill = argc > 1 && !strcmp(argv[1], "fill");
    if (argc < 2 || (!fill && strcmp(argv[1], "peek"))) { fprintf(stderr, "usage: leftover fill|peek [period periods]\n"); return 2; }
    struct pcm_config c = { .channels = 2, .rate = 96000, .format = PCM_FORMAT_S24_LE,
                            .period_size = argc > 2 ? (unsigned)atoi(argv[2]) : 4096,
                            .period_count = argc > 3 ? (unsigned)atoi(argv[3]) : 8 };
    c.start_threshold = c.period_size * c.period_count * 2;      /* never reached: it is not to start */
    struct pcm *p = pcm_open(0, 0, PCM_OUT | PCM_MMAP, &c);
    if (!p || !pcm_is_ready(p)) { fprintf(stderr, "leftover: open: %s\n", p ? pcm_get_error(p) : "?"); return 1; }
    void *areas = NULL;
    unsigned int offset = 0, frames = pcm_get_buffer_size(p);
    if (pcm_mmap_begin(p, &areas, &offset, &frames) || !areas) {
        fprintf(stderr, "leftover: mmap: %s\n", pcm_get_error(p));
        pcm_close(p);
        return 1;
    }
    volatile uint32_t *w = (volatile uint32_t *)areas;
    const unsigned long words = (unsigned long)pcm_get_buffer_size(p) * 2;
    unsigned long marked = 0, nonzero = 0;
    for (unsigned long i = 0; i < words; i++) {
        if (fill) w[i] = MARK;
        if (w[i] == MARK) marked++;
        if (w[i]) nonzero++;
    }
    printf("leftover %s: buffer %u frames (%lu words): %lu marked, %lu not zero\n", argv[1],
           pcm_get_buffer_size(p), words, marked, nonzero);
    pcm_close(p);
    return 0;
}
