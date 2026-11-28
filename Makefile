# Makefile - building NetHack, installing and testing the NetHack app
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

# dot-nethack: NetHack in Dot.
#
#   make nethack    fetch NetHack 3.6.7 and nethack-el's Lisp window
#                   port, and build the game into ~/.dot.d/nethack
#   make install    link nethack.janet into Dot's autoload folder
#   make test       run the tests against Dot's source (DOT_SRC), with
#                   the game in TEST_NETHACK (built there if need be)
#
# Installing links the module rather than copying it, so pulling this
# repository updates the app in Dot. None of it needs sudo.

DOT_HOME ?= $(HOME)/.dot.d
DOT_SRC ?= ../dot-pre-alpha
TEST_NETHACK ?= $(CURDIR)/build/nethack

nethack:
	PREFIX=$(DOT_HOME)/nethack sh tools/build-nethack.sh

install:
	mkdir -p $(DOT_HOME)/autoload
	ln -sf $(CURDIR)/nethack.janet $(DOT_HOME)/autoload/nethack.janet

uninstall:
	rm -f $(DOT_HOME)/autoload/nethack.janet

test:
	if [ ! -x $(TEST_NETHACK)/games/lib/nethackdir/nethack ]; then PREFIX=$(TEST_NETHACK) sh tools/build-nethack.sh; fi
	DOT_SRC=$(abspath $(DOT_SRC)) TEST_NETHACK=$(TEST_NETHACK) janet test/nethack.janet

clean:
	rm -rf build

.PHONY: nethack install uninstall test clean
