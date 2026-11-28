#!/bin/sh
# tools/build-nethack.sh - fetches NetHack 3.6.7 and the Lisp window
# port, and builds the game
#
# This file is part of Dot.
#
# Dot is free software; you are free to copy and/or modify it under the
# terms of the GNU General Public License (GPL) as published by the Free
# Software Foundation - version 3 or, at your option, any later version.
#
# Dot is distributed in the hope that it will be useful, but without any
# warranty; without even the implied warranty of merchantability or
# fitness for a particular purpose. See the file COPYING for further
# details.

# Fetch and build NetHack 3.6.7 with nethack-el's Lisp window port, which
# prints what the game shows as Lisp forms, a line each, instead of
# drawing a screen; Dot reads them. NetHack keeps its install folder in
# the program, so it is built for where it goes: PREFIX, from make
# nethack, ~/.dot.d/nethack.
#
#   make nethack                      (PREFIX=... sh tools/build-nethack.sh)
#
# Needs a C compiler, make, patch, curl and the ncurses headers. bison
# and flex aren't needed: NetHack ships the files they would make.

set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
SRC="$ROOT/build/src"
PREFIX="${PREFIX:-$HOME/.dot.d/nethack}"
NETHACK_URL=https://www.nethack.org/download/3.6.7/nethack-367-src.tgz
# nethack-el, at a commit known to work, for its enh-367.patch.
NETHACK_EL_REPO=https://github.com/emacsmirror/nethack.git
NETHACK_EL_COMMIT=78d8ed48ab0afeba25a83158d716d7e0176956d4
mkdir -p "$SRC"
cd "$SRC"

echo "NetHack 3.6.7..."
[ -f nethack-367-src.tgz ] || curl -fsSL -o nethack-367-src.tgz "$NETHACK_URL"

echo "nethack-el's Lisp window port..."
if [ ! -d nethack-el ]; then
    git init -q nethack-el
    git -C nethack-el remote add origin "$NETHACK_EL_REPO"
fi
git -C nethack-el fetch -q --depth 1 origin "$NETHACK_EL_COMMIT"
git -C nethack-el checkout -q FETCH_HEAD

# A fresh tree each time, so the patch always applies to clean sources.
rm -rf nethack
mkdir nethack
tar xzf nethack-367-src.tgz -C nethack --strip-components=1
cd nethack
patch -s -p1 < ../nethack-el/enh-367.patch

# The patch's hints, for one person: no setuid, installed under PREFIX.
sed -e 's/^GAMEPERM = 04755/GAMEPERM = 0755/' sys/unix/hints/lisp > sys/unix/hints/dot
(cd sys/unix && sh setup.sh hints/dot)

# The level and dungeon compilers' parsers, made already.
cp sys/share/lev_yacc.c sys/share/lev_lex.c sys/share/dgn_yacc.c sys/share/dgn_lex.c util/
cp sys/share/lev_comp.h sys/share/dgn_comp.h include/
touch util/lev_yacc.c util/lev_lex.c util/dgn_yacc.c util/dgn_lex.c include/lev_comp.h include/dgn_comp.h

echo "building (some minutes)..."
make -s PREFIX="$PREFIX" all >/dev/null
make -s PREFIX="$PREFIX" install >/dev/null

echo "Built:"
ls -l "$PREFIX/games"
