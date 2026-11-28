# test/nethack.janet - tests: playing the start of a real game of
# NetHack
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

# Tests: NetHack, run against Dot's source (DOT_SRC, or ../dot-pre-alpha
# beside this repository) and a NetHack built with the Lisp window port
# (TEST_NETHACK, or build/nethack). make test runs them.

(def dot-src (os/realpath (or (os/getenv "DOT_SRC") "../dot-pre-alpha")))
(array/insert module/paths 0 [(string dot-src "/:all:.janet") :source])
(use test/helpers)

(import spork/sh)
(import dot/buffer :as b)
(import dot/commands :as e)
(import dot/settings :as s)
(import dot/native :as n)

# This app, installed as make install installs it.
(os/mkdir (string test-home "/autoload"))
(os/symlink (string (os/cwd) "/nethack.janet") (string test-home "/autoload/nethack.janet"))
(import nethack :as nh)

(def folder (or (os/getenv "TEST_NETHACK") (string (os/cwd) "/build/nethack")))
(def dir (string folder "/games/lib/nethackdir"))

(print "-- nethack")

(defn until
  "Let the game run until `ok?` holds, or a few seconds pass."
  [ed ok?]
  (var t 0)
  (while (and (not (ok?)) (< t 800)) (ev/sleep 0.01) (e/run-posted ed) (++ t))
  (e/redraw ed)
  (ok?))

(defn key [ed s] (send ed (typed s)))

(if (not (os/stat (string dir "/nethack")))
  (print "skipped: no NetHack in " folder " (make nethack)")
  (do
    # A game left by an earlier run would be offered back first.
    (each f (os/dir dir) (when (string/find "tester" f) (os/rm (string dir "/" f))))
    (each f (or (os/dir (string dir "/save")) @[]) (when (string/find "tester" f) (os/rm (string dir "/save/" f))))
    (s/set-global :nethack/folder folder)
    (s/set-global :nethack/name "tester")
    (def ed (editor-with ""))
    (e/call-command ed :nethack/play)
    (def buf (e/current ed))
    (def game (buf :game))
    (check "nethack/play starts the game, in its own buffer"
           (and (= :nethack (buf :mode)) (until ed |(= (game :prompt) "number"))))
    (check "its question is in the game buffer"
           (string/find "Shall I pick a character for you?" (text-of ed)))
    (key ed "13456")                              # y
    # The story of the quest comes as a text window, to read and dismiss.
    (check "the opening story is a text buffer to read"
           (until ed |(= "nethack text" ((e/current ed) :name))))
    (check "with NetHack's text in it" (string/find "Book of" (text-of ed)))
    (key ed "8")
    (check "any key dismisses it, back to the game"
           (until ed |(and (= buf (e/current ed)) (= (game :prompt) "command"))))
    (check "the welcome is a message" (string/find "welcome to NetHack" (text-of ed)))
    (check "spc+i gives the status" (string/find "Dlvl:1" (e/mode-line ed buf)))
    (def t0 (get-in game [:status "time"]))
    (key ed "234")                                # s: search
    (check "typed keys are NetHack's commands: s searches"
           (until ed |(and (= (game :prompt) "command") (not= t0 (get-in game [:status "time"])))))
    (send ed (chord "134") (typed "134"))         # spc+m m
    (def map-buf (e/current ed))
    (check "spc+m m shows the map, the cursor on you"
           (and (= "nethack map" (map-buf :name))
                (= "@" (string/from-bytes (get-in map-buf [:lines (map-buf :line) (map-buf :col)] 32)))))
    (send ed (chord "134") (typed "134"))
    (check "and again goes back" (= buf (e/current ed)))
    (key ed "24")                                 # i: inventory
    (check "the inventory is a menu buffer, an item a line"
           (until ed |(and ((e/current ed) :menu) (string/find " - " (text-of ed)))))
    (key ed "8")
    (check "return leaves it" (until ed |(and (= buf (e/current ed)) (= (game :prompt) "command"))))
    (e/remove-buffer ed buf)
    (check "closing the game buffer ends NetHack" (game :ended))))

(finish)
