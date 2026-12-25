#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Builds boxweb and boxtool for the box. Needs python3 and arm-linux-gnueabihf-gcc.
set -e
cd "$(dirname "$0")"; OUT="${1:-.}"
python3 -c "b=open('page.html','rb').read();open('page.h','w').write('static const unsigned char page_html[]={'+','.join(map(str,b))+'};\nstatic const size_t page_html_len=%d;\n'%len(b))"
for P in boxweb boxtool boxshow; do arm-linux-gnueabihf-gcc -static -Os -s -march=armv7-a+vfpv4 -D_FILE_OFFSET_BITS=64 -Wall -Wno-unused-result $P.c -o "$OUT/$P"; done
