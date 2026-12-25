/* boxtool insmod FILE [params]   load a kernel module
 * boxtool eject /dev/sdX         switch a wifi stick that shows itself as a disk to wifi mode
 * boxtool usbreset /dev/bus/usb/BBB/DDD   reset one USB device */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <scsi/sg.h>
#include <linux/usbdevice_fs.h>
static int scsi(int f, unsigned char *cmd) {
    unsigned char sense[32]; sg_io_hdr_t h; memset(&h, 0, sizeof h);
    h.interface_id = 'S'; h.cmdp = cmd; h.cmd_len = 6; h.dxfer_direction = SG_DXFER_NONE; h.sbp = sense; h.mx_sb_len = sizeof sense; h.timeout = 5000;
    return ioctl(f, SG_IO, &h);
}
int main(int n, char **a) {
    if (n >= 3 && !strcmp(a[1], "insmod")) {
        struct stat s; int f = open(a[2], O_RDONLY); char *b, p[1024] = ""; int i; long got = 0, r;
        if (f < 0 || fstat(f, &s)) { perror(a[2]); return 1; }
        b = malloc(s.st_size); if (!b) return 1;
        while (got < s.st_size && (r = read(f, b + got, s.st_size - got)) > 0) got += r;
        if (got != s.st_size) { puts("read error"); return 1; }
        for (i = 3; i < n; i++) { strncat(p, a[i], sizeof p - strlen(p) - 2); strcat(p, " "); }
        if (syscall(SYS_init_module, b, got, p)) { printf("%s: %s\n", a[2], strerror(errno)); return errno == EEXIST ? 0 : 1; }
        printf("%s: loaded\n", a[2]); return 0;
    }
    if (n == 3 && !strcmp(a[1], "eject")) {
        unsigned char allow[6] = {0x1e}, stop[6] = {0x1b, 0, 0, 0, 2}; int f = open(a[2], O_RDONLY | O_NONBLOCK);
        if (f < 0) { perror(a[2]); return 1; }
        scsi(f, allow); if (scsi(f, stop)) { perror("eject"); return 1; }
        puts("ejected"); return 0;
    }
    if (n == 3 && !strcmp(a[1], "usbreset")) {
        int f = open(a[2], O_WRONLY); if (f < 0) { perror(a[2]); return 1; }
        if (ioctl(f, USBDEVFS_RESET, 0)) { perror("usbreset"); return 1; }
        puts("usb reset done"); return 0;
    }
    puts("usage: boxtool insmod FILE [params] | boxtool eject DEV | boxtool usbreset DEV"); return 2;
}
