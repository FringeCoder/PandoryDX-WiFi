/* names that newer kernels use, mapped to what Linux 4.4 calls them */
#ifndef AIC_COMPAT_44_H
#define AIC_COMPAT_44_H
#include <linux/version.h>
#if LINUX_VERSION_CODE < KERNEL_VERSION(6, 2, 0)
#define timer_delete(t) del_timer(t)
#define timer_delete_sync(t) del_timer_sync(t)
#endif
#endif
