// SPDX-License-Identifier: GPL-2.0
/*
 * aic_poke -- change one instruction of the loaded stock soc_aic.ko, so that it takes the period in
 * bytes (hiby-baseos/measurements/0038). An experiment. It never stays loaded: init always returns
 * an error, so there is nothing to unload. Undo the change by rebooting.
 *
 *   insmod aic_poke.ko            compare and report, write nothing
 *   insmod aic_poke.ko write=1    and, if everything matches, write
 */
#include <linux/init.h>
#include <linux/kallsyms.h>
#include <linux/kernel.h>
#include <linux/module.h>
#include <linux/moduleparam.h>
#include <linux/uaccess.h>
#include <asm/cacheflush.h>

#include "expect.h"

static int write;
module_param(write, int, 0);

static int __init aic_poke_init(void)
{
	unsigned long fn = kallsyms_lookup_name(AIC_FN);
	unsigned int i, w, now, differ = 0;
	unsigned int *at;

	if (!fn) {
		pr_info("aic_poke: STOP, no symbol %s\n", AIC_FN);
		return -ENOENT;
	}
	for (i = 0; i < ARRAY_SIZE(aic_expect); i++) {
		if (probe_kernel_read(&w, (void *)(fn + aic_expect[i].off), 4)) {
			pr_info("aic_poke: STOP, cannot read +0x%x\n", aic_expect[i].off);
			return -EFAULT;
		}
		if (w != aic_expect[i].word && differ++ < 8)
			pr_info("aic_poke: +0x%x is %08x, expected %08x\n",
				aic_expect[i].off, w, aic_expect[i].word);
	}
	at = (unsigned int *)(fn + AIC_AT);
	if (probe_kernel_read(&now, at, 4))
		return -EFAULT;
	pr_info("aic_poke: %s at %08lx, %zu words compared, %u differ; target %p holds %08x\n",
		AIC_FN, fn, ARRAY_SIZE(aic_expect), differ, at, now);
	if (differ || now != AIC_OLD) {
		pr_info("aic_poke: STOP, not the code that was read (or already changed); nothing written\n");
		return -EINVAL;
	}
	if (!write) {
		pr_info("aic_poke: all checks passed; write=0, nothing written\n");
		return -ECANCELED;
	}
	w = AIC_NEW;
	if (probe_kernel_write(at, &w, 4)) {
		pr_info("aic_poke: STOP, write refused\n");
		return -EFAULT;
	}
	flush_icache_range((unsigned long)at, (unsigned long)at + 4);
	probe_kernel_read(&now, at, 4);
	pr_info("aic_poke: written, target now reads %08x (%s)\n", now, now == AIC_NEW ? "as meant" : "NOT AS MEANT");
	return -ECANCELED;
}
module_init(aic_poke_init);
MODULE_LICENSE("GPL");
