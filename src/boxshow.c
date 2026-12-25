/* SPDX-License-Identifier: GPL-2.0-only
 * Copyright (C) 2026 FringeCoder
 * boxshow LINE...   shows lines of text on the cabinet's screen (/dev/fb0). First line is the title. */
#include <fcntl.h>
#include <linux/fb.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
#include "font.h"
static unsigned char *fb; static struct fb_var_screeninfo v; static struct fb_fix_screeninfo x; static size_t size;
static unsigned part(unsigned c, struct fb_bitfield b) { return b.length ? (c >> (8 - (b.length > 8 ? 8 : b.length))) << b.offset : 0; }
static void box(int l, int t, int w, int h, unsigned rgb) {
    unsigned c = part(rgb >> 16 & 255, v.red) | part(rgb >> 8 & 255, v.green) | part(rgb & 255, v.blue) | part(255, v.transp); int i, j;
    for (j = t; j < t + h; j++) for (i = l; i < l + w; i++) { size_t o; if (i < 0 || j < 0 || i >= (int)v.xres || j >= (int)v.yres) continue;
        o = (size_t)(j + (int)v.yoffset) * x.line_length + (size_t)(i + (int)v.xoffset) * (v.bits_per_pixel / 8); if (o + 4 > size) continue;
        if (v.bits_per_pixel == 16) *(unsigned short *)(void *)(fb + o) = (unsigned short)c; else *(unsigned *)(void *)(fb + o) = c; }
}
static void text(int l, int t, int z, const char *s, unsigned c) { int r, k; for (; *s; s++, l += 6 * z) if (*s >= 32 && *s < 127) for (r = 0; r < 11; r++) for (k = 0; k < 6; k++) if (font[*s - 32][r] >> (5 - k) & 1) box(l + k * z, t + r * z, z, z, c); }
int main(int n, char **a) {
    int i, f, z, max = 1, top; const char *test = getenv("BOXSHOW_TEST");      /* test: "file width height bits" */
    if (n < 2) { puts("usage: boxshow LINE..."); return 2; }
    if (test) { char p[200]; unsigned w, h, b; if (sscanf(test, "%199s %u %u %u", p, &w, &h, &b) != 4) return 2; f = open(p, O_RDWR | O_CREAT | O_TRUNC, 0600); v.xres = w; v.yres = h; v.bits_per_pixel = b; x.line_length = w * b / 8; x.smem_len = x.line_length * h; if (ftruncate(f, x.smem_len)) return 1;
        if (b == 16) { v.red.offset = 11; v.red.length = 5; v.green.offset = 5; v.green.length = 6; v.blue.length = 5; } else { v.red.offset = 16; v.green.offset = 8; v.red.length = v.green.length = v.blue.length = 8; } }
    else { f = open("/dev/fb0", O_RDWR); if (f < 0 || ioctl(f, FBIOGET_VSCREENINFO, &v) || ioctl(f, FBIOGET_FSCREENINFO, &x)) { perror("fb0"); return 1; } }
    if (v.bits_per_pixel != 16 && v.bits_per_pixel != 32) { printf("screen has %u bits\n", v.bits_per_pixel); return 1; }
    size = x.smem_len; fb = mmap(0, size, PROT_READ | PROT_WRITE, MAP_SHARED, f, 0); if (fb == MAP_FAILED) { perror("mmap"); return 1; }
    for (i = 1; i < n; i++) if ((int)strlen(a[i]) > max) max = (int)strlen(a[i]);
    z = (int)v.xres * 9 / 10 / (max * 6); i = (int)v.yres * 8 / 10 / (n * 15); if (i < z) z = i;
    if (z < 1) z = 1;
    if (z > 5) z = 5;
    box(0, 0, (int)v.xres, (int)v.yres, 0x101c40); top = ((int)v.yres - (n - 1) * 15 * z) / 2;
    for (i = 1; i < n; i++) text(((int)v.xres - (int)strlen(a[i]) * 6 * z) / 2, top + (i - 1) * 15 * z, z, a[i], i == 1 ? 0xffd84a : 0xffffff);
    if (!test) ioctl(f, FBIOPAN_DISPLAY, &v);
    printf("screen %ux%u %u bits\n", v.xres, v.yres, v.bits_per_pixel); return 0;
}
