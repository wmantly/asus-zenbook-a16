// SPDX-License-Identifier: GPL-2.0-only
/*
 * wsa_unlimit - raise the WSA speaker digital-volume cap on the Zenbook A16.
 *
 * snd-soc-x1e80100 calls snd_soc_limit_volume() on the four WSA RX digital
 * volumes, capping them at 81 (-3 dB) because Linux has no speaker protection
 * (SP/SP_VI). Windows drives the amps with SP active. This module raises that
 * platform_max to `limit` (84 = 0 dB, hard-capped at 90 = +6 dB here) on load
 * and restores the original cap on unload. It only changes the allowed range;
 * the actual volume is still set via amixer/UCM.
 *
 * Use at your own risk: higher digital gain without SP can overheat or
 * over-excurse the speakers. Keep the PipeWire limiters in the chain.
 */
#include <linux/module.h>
#include <sound/core.h>
#include <sound/control.h>
#include <sound/soc.h>

static int card_idx;
module_param(card_idx, int, 0444);
MODULE_PARM_DESC(card_idx, "ALSA card index (default 0)");
static int limit = 84;
module_param(limit, int, 0444);
MODULE_PARM_DESC(limit, "new platform_max, 84 = 0 dB (max 90)");

static const char * const names[] = {
	"WSA WSA_RX0 Digital Volume",  "WSA WSA_RX1 Digital Volume",
	"WSA2 WSA_RX0 Digital Volume", "WSA2 WSA_RX1 Digital Volume",
};
static int saved[ARRAY_SIZE(names)];

static int apply(bool restore)
{
	struct snd_card *card = snd_card_ref(card_idx);
	int i, n = 0;

	if (!card)
		return -ENODEV;
	for (i = 0; i < ARRAY_SIZE(names); i++) {
		struct snd_kcontrol *kc = snd_ctl_find_id_mixer(card, names[i]);
		struct soc_mixer_control *mc;
		int v;

		if (!kc || kc->put != snd_soc_put_volsw)
			continue;
		mc = (struct soc_mixer_control *)kc->private_value;
		if (restore) {
			if (!saved[i])
				continue;
			v = saved[i];
		} else {
			saved[i] = mc->platform_max;
			v = limit;
		}
		if (v > mc->max - mc->min)
			continue;
		mc->platform_max = v;
		snd_ctl_notify(card, SNDRV_CTL_EVENT_MASK_INFO, &kc->id);
		pr_info("wsa_unlimit: %s platform_max %d -> %d\n", names[i],
			restore ? limit : saved[i], v);
		n++;
	}
	snd_card_unref(card);
	return n ? 0 : -ENOENT;
}

static int __init wsa_unlimit_init(void)
{
	if (limit < 1 || limit > 90)
		return -EINVAL;
	return apply(false);
}

static void __exit wsa_unlimit_exit(void)
{
	apply(true);
}

module_init(wsa_unlimit_init);
module_exit(wsa_unlimit_exit);
MODULE_DESCRIPTION("Raise the WSA speaker digital volume cap (Zenbook A16)");
MODULE_LICENSE("GPL");
