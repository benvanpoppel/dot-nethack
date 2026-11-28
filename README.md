# dot-nethack

[NetHack](https://www.nethack.org) 3.6.7 for [Dot](../dot-pre-alpha),
played the braille way. Dot runs the real game, built with
[nethack-el](https://github.com/emacsmirror/nethack)'s Lisp window port,
which prints what the game would show as Lisp forms instead of drawing a
screen. Dot reads them and gives you its own ways of reading: the
messages a line at a time, the map as computer braille, menus as
buffers, and the status a key away.

It is an app kept apart from Dot: one module, `nethack.janet`, that Dot
loads from `~/.dot.d/autoload` the first time you use it.

## Installing

```
make nethack    # fetch NetHack and the Lisp port, and build the game
                # into ~/.dot.d/nethack (some minutes)
make install    # link nethack.janet into ~/.dot.d/autoload
```

Building needs a C compiler, make, patch, curl and the ncurses headers
(`libncurses-dev`); bison and flex aren't needed. None of it needs sudo.

## Playing

Choose nethack on the spc+13478 menu, or run `nethack/play`. Your game
is a buffer of NetHack's messages, a line each, read with every usual
key. What you type goes to the game, as NetHack's own keys:

| Keys | |
| --- | --- |
| h j k l y u b n | Move (capitals: run) |
| s, i, e, q, w, W... | NetHack's commands, as its Guidebook gives them |
| digits first | A count: 20 s searches twenty times |
| # | A command by name, completed with spc+45: pray, loot, kick... |
| spc+m m | The map, in computer braille, the cursor on you; again, back |
| spc+m c | A command by name, as # |
| spc+i | The status: level, hit points, power, armour, experience, gold, turns, hunger, conditions |

When NetHack asks a question, it is in the game buffer and on the
display: type the letter. Dot 8 takes the default and dot 7 is escape.
A direction is a movement key, or `.` or `s` for yourself.

Menus (your inventory, what to pick up) open in a buffer of their own,
an item a line with its letter. Type an item's letter, or press return
on its line. Where you can choose several, letters mark them (a + shows
it) and return is done. q backs out. A page of text, such as the story
at the start, closes with any key.

NetHack's own options are in `~/.dot.d/nethack/nethackrc`, written the
first time with what suits braille. Change it as you like, but keep
`windowtype:lisp`: it is how Dot and NetHack talk. The `nethack/name`
setting is the name you play under, and NetHack keeps your saved game
by it.

`DOT_NETHACK_LOG=file` logs everything said each way, for finding what
went wrong.

## Tests

```
make test     # against ../dot-pre-alpha, or DOT_SRC=/path/to/dot
```

They play the start of a real game with a NetHack built in
`build/nethack` (built there the first time).

## Licences

This app is part of Dot, and like Dot is free software under the GNU
General Public License, version 3 or (at your option) any later
version, with no warranty. See `COPYING` for the full text.

NetHack is under the NetHack General Public License; nethack-el's
patch is under a modified 3-clause BSD licence. Both are fetched and
built here, not kept in this repository.
