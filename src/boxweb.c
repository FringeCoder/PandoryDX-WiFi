/* SPDX-License-Identifier: GPL-2.0-only
 * Copyright (C) 2026 FringeCoder
 * Small web page to copy games to the USB stick of a Pandora Box, plus an mDNS answer for "pandora.local".
 * boxweb ROOT PORT PASSWORDFILE   (user name: box) */
#include <arpa/inet.h>
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <net/if.h>
#include <netinet/in.h>
#include <netpacket/packet.h>
#include <net/ethernet.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <unistd.h>
#include "page.h"
static const char *root; static char want[200];
static void out(int c, const char *p, size_t n) { while (n) { ssize_t k = write(c, p, n); if (k <= 0) _exit(0); p += k; n -= (size_t)k; } }
static void reply(int c, const char *st, const char *type, const char *extra, const char *b, size_t n) {
    char h[400]; int k = snprintf(h, sizeof h, "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %zu\r\nConnection: close\r\nCache-Control: no-store\r\nX-Frame-Options: DENY\r\n%s\r\n", st, type, n, extra);
    out(c, h, (size_t)k); out(c, b, n);
}
static void msg(int c, const char *st, const char *t) { reply(c, st, "text/plain; charset=utf-8", "", t, strlen(t)); }
static void b64(const char *s, char *d) {
    static const char t[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"; size_t n = strlen(s), i;
    for (i = 0; i < n; i += 3) { unsigned v = (unsigned char)s[i] << 16 | (i + 1 < n ? (unsigned char)s[i + 1] << 8 : 0) | (i + 2 < n ? (unsigned char)s[i + 2] : 0);
        *d++ = t[v >> 18]; *d++ = t[v >> 12 & 63]; *d++ = i + 1 < n ? t[v >> 6 & 63] : '='; *d++ = i + 2 < n ? t[v & 63] : '='; }
    *d = 0;
}
/* only game folders: roms_xxx at the top (not roms_pandory itself) and roms_pandory/xxx, never the scripts folder */
static int okfolder(const char *d) {
    const char *s = d, *p; if (strncmp(d, "roms_", 5)) return 0;
    if (!strncmp(d, "roms_pandory", 12)) { if (d[12] != '/') return 0; s = d + 13; if (!strcasecmp(s, "scripts")) return 0; }
    if (!*s) return 0;
    for (p = s; *p; p++) if (!isalnum((unsigned char)*p) && *p != '_' && *p != '-') return 0;
    char full[600]; struct stat st; snprintf(full, sizeof full, "%s/%s", root, d); return !lstat(full, &st) && S_ISDIR(st.st_mode);
}
static int okname(const char *n) {
    size_t l = strlen(n); const char *p; if (!l || l > 200 || *n == '.' || n[l - 1] == '.' || n[l - 1] == ' ') return 0;
    for (p = n; *p; p++) if ((unsigned char)*p < 32 || *p == 127 || strchr("/\\:*?\"<>|", *p)) return 0;
    return 1;
}
static int hex(int c) { return isdigit(c) ? c - '0' : (c = tolower(c), c >= 'a' && c <= 'f') ? c - 'a' + 10 : -1; }
static int arg(const char *q, const char *k, char *d, size_t max) {
    size_t kl = strlen(k), n = 0;
    while (q && *q) {
        if (!strncmp(q, k, kl) && q[kl] == '=') {
            for (q += kl + 1; *q && *q != '&'; q++) { int ch = *q;
                if (ch == '%') { int a = hex((unsigned char)q[1]), b = a < 0 ? -1 : hex((unsigned char)q[2]); if (b < 0) return 0; ch = a * 16 + b; q += 2; if (!ch) return 0; }
                if (n + 1 >= max) return 0;
                d[n++] = (char)ch; }
            d[n] = 0; return 1; }
        q = strchr(q, '&'); if (q) q++; }
    return 0;
}
struct sb { char *p; size_t n, cap; };
static void add(struct sb *b, const char *f, ...) {
    va_list a; int k; if (b->cap - b->n < 2048) { b->cap = b->cap * 2 + 8192; b->p = realloc(b->p, b->cap); if (!b->p) _exit(1); }
    va_start(a, f); k = vsnprintf(b->p + b->n, b->cap - b->n, f, a); va_end(a); if (k > 0) b->n += (size_t)k;
}
static void addstr(struct sb *b, const char *s) { add(b, "\""); for (; *s; s++) if (*s == '"' || *s == '\\') add(b, "\\%c", *s); else if ((unsigned char)*s < 32) add(b, "\\u%04x", *s); else add(b, "%c", *s); add(b, "\""); }
static void folders(int c) {
    struct sb b = {0}; int first = 1, pass; add(&b, "[");
    for (pass = 0; pass < 2; pass++) { char base[600]; DIR *d; struct dirent *e; snprintf(base, sizeof base, "%s%s", root, pass ? "" : "/roms_pandory"); if (!(d = opendir(base))) continue;
        while ((e = readdir(d))) { char n[300]; snprintf(n, sizeof n, "%s%s", pass ? "" : "roms_pandory/", e->d_name); if (!okfolder(n)) continue; if (!first) add(&b, ","); first = 0; addstr(&b, n); }
        closedir(d); }
    add(&b, "]"); reply(c, "200 OK", "application/json", "", b.p, b.n);
}
static void list(int c, const char *d) {
    struct sb b = {0}; char p[1000]; struct statvfs v; struct dirent *e; struct stat s; int first = 1; DIR *h;
    snprintf(p, sizeof p, "%s/%s", root, d); h = opendir(p); if (!h || statvfs(p, &v)) { msg(c, "500 Error", "cannot read"); return; }
    add(&b, "{\"free\":%llu,\"files\":[", (unsigned long long)v.f_bavail * v.f_frsize);
    while ((e = readdir(h))) { if (*e->d_name == '.') continue; snprintf(p, sizeof p, "%s/%s/%s", root, d, e->d_name); if (stat(p, &s) || !S_ISREG(s.st_mode)) continue;
        add(&b, first ? "{\"n\":" : ",{\"n\":"); first = 0; addstr(&b, e->d_name); add(&b, ",\"s\":%lld}", (long long)s.st_size); }
    add(&b, "]}"); reply(c, "200 OK", "application/json", "", b.p, b.n);
}
static void upload(int c, const char *d, const char *n, const char *start, size_t have, long long len) {
    static char buf[131072]; char tmp[1000], dst[1000]; struct statvfs v; int f, bad = 0; long long left = len; size_t fill = have;
    snprintf(dst, sizeof dst, "%s/%s/%s", root, d, n); snprintf(tmp, sizeof tmp, "%s/%s/.part%d", root, d, (int)getpid());
    if (len > 0xfffffffeLL) { msg(c, "413 Too large", "the file is too large for this stick"); return; }
    if (statvfs(root, &v) || (unsigned long long)v.f_bavail * v.f_frsize < (unsigned long long)len + 1048576) { msg(c, "507 Full", "not enough space on the stick"); return; }
    f = open(tmp, O_WRONLY | O_CREAT | O_TRUNC, 0644); if (f < 0) { msg(c, "500 Error", "cannot write to the stick"); return; }
    memcpy(buf, start, have);
    for (;;) {
        if (fill == sizeof buf || (long long)fill >= left) { size_t w = (long long)fill > left ? (size_t)left : fill, o = 0; while (o < w) { ssize_t k = write(f, buf + o, w - o); if (k <= 0) { bad = 1; break; } o += (size_t)k; } if (bad) break; left -= (long long)w; fill = 0; if (left <= 0) break; }
        ssize_t k = read(c, buf + fill, sizeof buf - fill); if (k <= 0) { bad = 2; break; } fill += (size_t)k;
    }
    if (fsync(f)) bad = 1;
    if (close(f)) bad = 1;
    if (!bad && rename(tmp, dst)) bad = 1;
    if (bad) unlink(tmp);
    if (bad == 2) return;
    msg(c, bad ? "500 Error" : "200 OK", bad ? "writing to the stick failed" : "ok");
}
/* ---- settings of one Amiga game: the same file as the menu of PandoryDX-Amiga uses, named after the size and last part of the zip ---- */
#define SETDIR "pandory_config/amiga-settings"
static int amigagame(const char *d, const char *n) { size_t l = strlen(n); return !strncmp(d, "roms_pandory/amiga", 18) && strcmp(d, "roms_pandory/amiga-trackball") && l > 4 && !strcasecmp(n + l - 4, ".zip"); }
static int setfile(const char *d, const char *n, char *out, size_t max) {
    static unsigned char b[4096]; char p[1000]; unsigned h = 2166136261u; struct stat s; ssize_t k, i; int f;
    snprintf(p, sizeof p, "%s/%s/%s", root, d, n); f = open(p, O_RDONLY); if (f < 0) return 0;
    if (fstat(f, &s) || !S_ISREG(s.st_mode) || !s.st_size) { close(f); return 0; }
    lseek(f, s.st_size > (off_t)sizeof b ? s.st_size - (off_t)sizeof b : 0, SEEK_SET); k = read(f, b, sizeof b); close(f); if (k <= 0) return 0;
    for (i = 0; i < k; i++) h = (h ^ b[i]) * 16777619u;
    snprintf(out, max, "%s/" SETDIR "/%08x-%lld.txt", root, h, (long long)s.st_size); return 1;
}
static void getset(int c, const char *d, const char *n) {
    char p[1000], b[2048]; int f; ssize_t k = 0;
    if (!setfile(d, n, p, sizeof p)) { msg(c, "404 Not found", "this game is not there"); return; }
    f = open(p, O_RDONLY); if (f >= 0) { k = read(f, b, sizeof b); close(f); if (k < 0) k = 0; }
    reply(c, "200 OK", "text/plain; charset=utf-8", "", b, (size_t)k);
}
static void putset(int c, const char *d, const char *n, const char *start, size_t have, long long len) {
    char p[1000], t[1010], b[2048]; size_t i, line = 0, fill = have; int f, ok, key = 1;
    if (len < 0 || len > (long long)sizeof b || (long long)have > len) { msg(c, "400 Bad", "too long"); return; }
    memcpy(b, start, have); while ((long long)fill < len) { ssize_t k = read(c, b + fill, (size_t)len - fill); if (k <= 0) return; fill += (size_t)k; }
    for (i = 0; i < fill; i++) {                              /* only lines like name=value */
        char x = b[i]; if (x == '\n') { if (key) break; key = 1; line = i + 1; continue; }
        if (key && x == '=' && i > line) { key = 0; continue; }
        if (key ? !(islower((unsigned char)x) || isdigit((unsigned char)x) || x == '_') : !(isalnum((unsigned char)x) || strchr(" _.%+-", x)) || !x) break; }
    if (i < fill || (fill && b[fill - 1] != '\n')) { msg(c, "400 Bad", "not a setting"); return; }
    if (!setfile(d, n, p, sizeof p)) { msg(c, "404 Not found", "this game is not there"); return; }
    if (!fill) { if (unlink(p) && errno != ENOENT) msg(c, "500 Error", "cannot write to the stick"); else msg(c, "200 OK", "ok"); return; }
    snprintf(t, sizeof t, "%s/pandory_config", root); mkdir(t, 0755); snprintf(t, sizeof t, "%s/" SETDIR, root); mkdir(t, 0755);
    snprintf(t, sizeof t, "%s.tmp", p); f = open(t, O_WRONLY | O_CREAT | O_TRUNC, 0644); if (f < 0) { msg(c, "500 Error", "cannot write to the stick"); return; }
    ok = write(f, b, fill) == (ssize_t)fill; if (fsync(f)) ok = 0;
    if (close(f)) ok = 0;
    if (ok && rename(t, p)) ok = 0;
    if (!ok) unlink(t);
    msg(c, ok ? "200 OK" : "500 Error", ok ? "ok" : "writing to the stick failed");
}
static char *header(char *h, const char *k) { size_t l = strlen(k); char *p = h; while ((p = strstr(p, "\r\n"))) { p += 2; if (!strncasecmp(p, k, l) && p[l] == ':') { p += l + 1; while (*p == ' ') p++; return p; } } return 0; }
static int is(const char *p, const char *v) { size_t l = strlen(v); return p && !strncmp(p, v, l) && (p[l] == '\r' || !p[l]); }
static void serve(int c) {
    static char h[16384]; size_t n = 0; char *e = 0, *q, *path, *sp, d[300], f[300]; struct timeval tv = {60, 0}; long long len = 0; char *p;
    setsockopt(c, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv); setsockopt(c, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv);
    while (!e) { ssize_t k; if (n >= sizeof h - 1 || (k = read(c, h + n, sizeof h - 1 - n)) <= 0) return; n += (size_t)k; h[n] = 0; e = strstr(h, "\r\n\r\n"); }
    size_t have = n - (size_t)(e + 4 - h); e[2] = 0;
    if (!is(header(h, "Authorization"), want)) { sleep(1); reply(c, "401 Unauthorized", "text/plain", "WWW-Authenticate: Basic realm=\"Pandora Box, user name box\"\r\n", "password needed", 15); return; }
    path = strchr(h, ' '); if (!path) return;
    *path++ = 0; sp = strchr(path, ' '); if (!sp) return;
    p = header(sp, "Content-Length"); if (p) { char *end; errno = 0; len = strtoll(p, &end, 10); if (errno || end == p || len < 0) { msg(c, "400 Bad", "length"); return; } }
    int mine = is(header(sp, "X-Box"), "1"); *sp = 0; q = strchr(path, '?'); if (q) *q++ = 0;
    if (!strcmp(h, "GET")) {
        if (!strcmp(path, "/")) reply(c, "200 OK", "text/html; charset=utf-8", "", (const char *)page_html, page_html_len);
        else if (!strcmp(path, "/folders")) folders(c);
        else if (!strcmp(path, "/list") && arg(q, "d", d, sizeof d) && okfolder(d)) list(c, d);
        else if (!strcmp(path, "/settings") && arg(q, "d", d, sizeof d) && okfolder(d) && arg(q, "n", f, sizeof f) && okname(f) && amigagame(d, f)) getset(c, d, f);
        else msg(c, "404 Not found", "not found");
        return; }
    if (!mine) { msg(c, "403 Forbidden", "not allowed"); return; }        /* other web sites cannot send this header */
    if (!strcmp(h, "POST") && !strcmp(path, "/restart")) { msg(c, "200 OK", "ok"); shutdown(c, SHUT_WR); sync(); sleep(1); execlp("reboot", "reboot", (char *)0); return; }
    int set = !strcmp(path, "/settings");
    if ((!set && strcmp(path, "/file")) || !arg(q, "d", d, sizeof d) || !okfolder(d) || !arg(q, "n", f, sizeof f) || !okname(f) || (set && !amigagame(d, f))) { msg(c, "400 Bad", "this name or folder is not allowed"); return; }
    if (set) { if (strcmp(h, "PUT")) msg(c, "405 No", "method"); else if (!p) msg(c, "411 Length", "no length"); else putset(c, d, f, e + 4, have, len); return; }
    if (!strcmp(h, "PUT")) { if (!p) msg(c, "411 Length", "no length"); else upload(c, d, f, e + 4, have, len); }
    else if (!strcmp(h, "DELETE")) { char t[1000]; snprintf(t, sizeof t, "%s/%s/%s", root, d, f); if (unlink(t)) msg(c, "500 Error", "cannot delete"); else msg(c, "200 OK", "ok"); }
    else msg(c, "405 No", "method");
}
/* ---- answers "who is pandora.local?" on the local network ----
 * The box's kernel has no IP multicast, so this reads and writes whole packets instead of using a normal socket. */
static unsigned short ipsum(const unsigned char *p, int n) { unsigned v = 0; int i; for (i = 0; i < n; i += 2) v += (unsigned)(p[i] << 8 | p[i + 1]); while (v >> 16) v = (v & 0xffff) + (v >> 16); return (unsigned short)~v; }
static const unsigned char dnsname[] = "\7pandora\5local", group[4] = {224, 0, 0, 251}, groupmac[6] = {1, 0, 0x5e, 0, 0, 0xfb};
/* to = 0: to everybody, otherwise a direct answer to an old style question */
static void answer(int s, int ifi, const unsigned char *ip, const unsigned char *to, const unsigned char *mac, int port, const unsigned char *id) {
    static const unsigned char q[] = {0, 1, 0, 1}, shortlived[] = {0, 1, 0, 1, 0, 0, 0, 10, 0, 4}, normal[] = {0, 1, 0x80, 1, 0, 0, 0, 120, 0, 4};
    unsigned char r[200] = {0}, *d = r + 28; size_t z = 12; struct sockaddr_ll l; int n; unsigned short c;
    if (to) { d[0] = id[0]; d[1] = id[1]; d[5] = 1; } d[2] = 0x84; d[7] = 1;
    if (to) { memcpy(d + z, dnsname, sizeof dnsname); z += sizeof dnsname; memcpy(d + z, q, 4); z += 4; }
    memcpy(d + z, dnsname, sizeof dnsname); z += sizeof dnsname; memcpy(d + z, to ? shortlived : normal, 10); z += 10; memcpy(d + z, ip, 4); z += 4;
    n = (int)z + 28; r[0] = 0x45; r[2] = (unsigned char)(n >> 8); r[3] = (unsigned char)n; r[6] = 0x40; r[8] = 255; r[9] = 17; memcpy(r + 12, ip, 4); memcpy(r + 16, to ? to : group, 4);
    c = ipsum(r, 20); r[10] = (unsigned char)(c >> 8); r[11] = (unsigned char)c;
    if (!to) port = 5353;
    r[20] = 5353 >> 8; r[21] = 5353 & 255; r[22] = (unsigned char)(port >> 8); r[23] = (unsigned char)port; r[24] = (unsigned char)((z + 8) >> 8); r[25] = (unsigned char)(z + 8);
    memset(&l, 0, sizeof l); l.sll_family = AF_PACKET; l.sll_protocol = htons(ETH_P_IP); l.sll_ifindex = ifi; l.sll_halen = 6; memcpy(l.sll_addr, to ? mac : groupmac, 6);
    sendto(s, r, (size_t)n, 0, (struct sockaddr *)&l, sizeof l);
}
static int asks(const unsigned char *b, int n) {
    int qd, o = 12, i, k; if (n < 12 || b[2] & 0x80) return 0;
    qd = b[4] << 8 | b[5];
    for (i = 0; i < qd && o < n; i++) { int st = o; while (o < n && b[o] && b[o] < 64) o += b[o] + 1; if (o >= n || b[o]) return 0; o++; if (o + 4 > n) return 0;
        if (o - st == (int)sizeof dnsname) { for (k = 0; k < (int)sizeof dnsname && tolower(b[st + k]) == dnsname[k]; k++); if (k == (int)sizeof dnsname && b[o] == 0 && (b[o + 1] == 1 || b[o + 1] == 255)) return 1; }
        o += 4; }
    return 0;
}
static int myip(int s, const char *dev, unsigned char *ip) { struct ifreq f; memset(&f, 0, sizeof f); strcpy(f.ifr_name, dev); f.ifr_addr.sa_family = AF_INET; if (ioctl(s, SIOCGIFADDR, &f)) return 0; memcpy(ip, &((struct sockaddr_in *)&f.ifr_addr)->sin_addr, 4); return 1; }
static void mdns(void) {
    unsigned char b[1600], ip[4]; struct sockaddr_ll l, from; struct packet_mreq m; struct timeval tv = {60, 0}; socklen_t fl; ssize_t n; int u = socket(AF_INET, SOCK_DGRAM, 0), s, h;
    for (;; sleep(5)) {
        memset(&l, 0, sizeof l); l.sll_family = AF_PACKET; l.sll_protocol = htons(ETH_P_IP); l.sll_ifindex = (int)if_nametoindex("wlan0");
        if (!l.sll_ifindex || !myip(u, "wlan0", ip) || (s = socket(AF_PACKET, SOCK_DGRAM, htons(ETH_P_IP))) < 0) continue;
        memset(&m, 0, sizeof m); m.mr_ifindex = l.sll_ifindex; m.mr_type = PACKET_MR_MULTICAST; m.mr_alen = 6; memcpy(m.mr_address, groupmac, 6);
        if (bind(s, (struct sockaddr *)&l, sizeof l)) { close(s); continue; }
        setsockopt(s, SOL_PACKET, PACKET_ADD_MEMBERSHIP, &m, sizeof m); setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv);
        answer(s, l.sll_ifindex, ip, 0, 0, 0, 0);
        while (fl = sizeof from, (n = recvfrom(s, b, sizeof b, 0, (struct sockaddr *)&from, &fl)) > 0) {
            if (n < 28 || b[0] >> 4 != 4 || b[9] != 17 || (b[6] & 0x3f) || b[7] || from.sll_pkttype == PACKET_OUTGOING) continue;
            h = (b[0] & 15) * 4; if (h < 20 || n < h + 20 || b[h + 2] != 5353 >> 8 || b[h + 3] != (5353 & 255) || !asks(b + h + 8, (int)n - h - 8) || !myip(u, "wlan0", ip)) continue;
            int port = b[h] << 8 | b[h + 1];
            if (port != 5353) answer(s, l.sll_ifindex, ip, b + 12, from.sll_addr, port, b + h + 8); else answer(s, l.sll_ifindex, ip, 0, 0, 0, 0);
        }
        close(s);
    }
}
int main(int n, char **a) {
    int s, one = 1, c, kids = 0; struct sockaddr_in in = {0}; char pw[100] = "", up[120], e[180]; FILE *f;
    if (n != 4) { puts("usage: boxweb ROOT PORT PASSWORDFILE"); return 2; }
    root = a[1]; f = fopen(a[3], "r"); if (!f || !fgets(pw, sizeof pw, f)) { puts("no password"); return 1; }
    fclose(f); pw[strcspn(pw, "\r\n")] = 0; if (!*pw) { puts("no password"); return 1; }
    snprintf(up, sizeof up, "box:%s", pw); b64(up, e); snprintf(want, sizeof want, "Basic %s", e);
    signal(SIGPIPE, SIG_IGN); s = socket(AF_INET, SOCK_STREAM, 0); setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &one, sizeof one);
    in.sin_family = AF_INET; in.sin_port = htons((unsigned short)atoi(a[2])); if (bind(s, (struct sockaddr *)&in, sizeof in) || listen(s, 8)) { perror("boxweb"); return 1; }
    if (fork()) return 0;                                    /* go on in the background */
    setsid(); chdir("/"); { int z = open("/dev/null", O_RDWR); dup2(z, 0); dup2(z, 1); dup2(z, 2); }
    if (!fork()) { close(s); mdns(); }
    for (;;) { c = accept(s, 0, 0); while (waitpid(-1, 0, WNOHANG) > 0) kids--; if (c < 0) continue;
        if (kids < 12) { pid_t p = fork(); if (!p) { close(s); serve(c); shutdown(c, SHUT_WR); _exit(0); } if (p > 0) kids++; }
        close(c); }
}
