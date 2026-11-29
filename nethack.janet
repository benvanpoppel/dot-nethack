# nethack.janet - NetHack, through nethack-el's Lisp window port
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

# NetHack in Dot.
#
# Dot runs NetHack 3.6.7 built with nethack-el's Lisp window port: the
# game prints what it would show as Lisp forms, a line each -
#
#   (nethack-nhapi-message 'atr-none "You see here a dagger.")
#   (nethack-nhapi-print-glyph 30 1 8 2368 853 45)
#
# - and, when it wants something, a prompt saying what: "command> ",
# "number> ", "string> ", "menu> ", "direction> " or "dummy> ". This file
# reads the forms and turns them into Dot's own ways of reading:
#
#   the game buffer   its messages, a line each, read with the usual keys;
#                     what you type goes to the game, NetHack's own keys
#                     (s searches, h j k l y u b n move, digits first are
#                     a count)
#   questions         asked in the game buffer and on the display: type
#                     the letter; dot 8 takes the default, dot 7 is escape
#   menus             a buffer of their own, an item a line: type an
#                     item's letter, or return on it; where you pick
#                     several, letters mark them and return is done; q or
#                     spc+123456 backs out
#   spc+m m           the map, in computer braille, the cursor on you;
#                     spc+m m again goes back to the messages
#   spc+i spc+i       the status: level, hit points, power, armour,
#                     experience, turns, and how you are
#   spc+m c           any command by name, completed with spc+45: kick,
#                     pray, loot...
#
# NetHack's own options file is ~/.dot.d/nethack/nethackrc, written the
# first time with what suits playing by braille; change it as you like,
# but keep windowtype:lisp.

(import spork/path)
(import dot/native :as n)
(import dot/buffer :as b)
(import dot/cells)
(import dot/commands :prefix "")

(defgroup nethack "NetHack." :parent :dot)

(defsetting nethack/folder "~/.dot.d/nethack"
  "Where NetHack is installed: make install in dot-nethack puts it in
  ~/.dot.d/nethack."
  :type :string :group :nethack)

(defsetting nethack/name "player"
  "The name you play under; NetHack keeps your saved game by it."
  :type :string :group :nethack)

(defn- game-dir [] (string (expand-home (setting nil :nethack/folder)) "/games/lib/nethackdir"))
(defn- options-file [] (string (expand-home (setting nil :nethack/folder)) "/nethackrc"))

(def- default-options
  ``# NetHack's options, for playing in Dot. windowtype:lisp must stay:
# it is how Dot and NetHack talk. See NetHack's Guidebook for the rest.
OPTIONS=windowtype:lisp
# Say when you walk into a wall, rather than nothing happening.
OPTIONS=mention_walls
# Ask before attacking a peaceful creature, and before leaving a shop with
# unpaid goods.
OPTIONS=confirm
``)

(defn- log
  "With DOT_NETHACK_LOG set to a file name, everything said each way is
  added to that file."
  [dir text]
  (when-let [f (os/getenv "DOT_NETHACK_LOG")]
    (spit f (string dir " " text "\n") :a)))

# ------------------------------------------------------------------
# NetHack's keys and the names the Lisp port wants for them

(def- key-commands
  "NetHack's own keys: key -> the command's name."
  {"h" "gowest" "j" "gosouth" "k" "gonorth" "l" "goeast"
   "y" "gonorthwest" "u" "gonortheast" "b" "gosouthwest" "n" "gosoutheast"
   "H" "gowestontop" "J" "gosouthontop" "K" "gonorthontop" "L" "goeastontop"
   "Y" "gonorthwestontop" "U" "gonortheastontop" "B" "gosouthwestontop" "N" "gosoutheastontop"
   "_" "travel" "^" "idtrap" "a" "apply" "A" "remarm" "c" "close" "d" "drop"
   "D" "ddrop" "e" "eat" "E" "engrave" "f" "fire" "i" "inv" "I" "typeinv"
   "o" "open" "O" "set" "p" "pay" "P" "puton" "q" "drink" "Q" "wieldquiver"
   "r" "read" "R" "remring" "s" "search" "S" "save" "t" "throw" "T" "takeoff"
   "v" "simpleversion" "V" "history" "w" "wield" "W" "wear" "x" "swapweapon"
   "z" "zap" "Z" "cast" "<" "up" ">" "down" "/" "whatis" "?" "help"
   "&" "whatdoes" "\\" "discovered" "." "null" ":" "look" ";" "quickwhatis"
   "," "pickup" "@" "togglepickup" "*" "prinuse" "$" "countgold" "+" "listspells"
   "C" "callmon" "F" "fight" "g" "movenear" "G" "move" "m" "movenopickuporfight"
   "M" "movenopickup" ")" "showweapon" "[" "showarmor" "=" "showrings"
   "\"" "showamulet" "(" "showtool"})

(def- named-commands
  "Every command the Lisp port takes by name, for spc+m c."
  (sorted (distinct
            (array/concat (values key-commands)
                          @["gowestnear" "gosouthnear" "gonorthnear" "goeastnear" "gonorthwestnear"
                            "gonortheastnear" "gosouthwestnear" "gosoutheastnear" "kick" "redraw"
                            "teleport" "attributes" "again" "pray" "adjust" "chat" "conduct" "dip"
                            "enhance" "force" "invoke" "jump" "loot" "monster" "name" "offer" "quit"
                            "ride" "rub" "sit" "turn" "twoweapon" "untrap" "version" "wipe"]))))

(def- directions
  "Keys for a direction, as the Lisp port wants it."
  {"k" "n" "j" "s" "l" "e" "h" "w" "u" "ne" "y" "nw" "n" "se" "b" "sw"
   "<" "up" ">" "down" "." "self" "s" "self"})

# ------------------------------------------------------------------
# Reading the forms

(defn- janet-text
  "A line of the port's Lisp as Janet can read it: coordinates are
  written (x,y), and a comma is something else to Janet."
  [line]
  (def out @"")
  (var in-string false)
  (var escaped false)
  (each c line
    (cond
      escaped (do (buffer/push-byte out c) (set escaped false))
      (and in-string (= c (chr "\\"))) (do (buffer/push-byte out c) (set escaped true))
      (= c (chr "\"")) (do (buffer/push-byte out c) (set in-string (not in-string)))
      (and (not in-string) (= c (chr ","))) (buffer/push-byte out (chr " "))
      (buffer/push-byte out c)))
  out)

(defn- plain
  "A form's argument without its quote: 'atr-none is atr-none."
  [x]
  (if (and (tuple? x) (= 'quote (first x))) (in x 1) x))

(defn read-form
  "One line of the port's output as [name args], name a string without
  the nethack-nhapi- prefix; nil for a line that isn't a form."
  [line]
  (def [ok v] (protect (parse (janet-text line))))
  (when (and ok (tuple? v) (symbol? (first v)))
    (def name (string (first v)))
    [(if (string/has-prefix? "nethack-nhapi-" name) (string/slice name 14) name)
     (map plain (slice v 1))]))

# ------------------------------------------------------------------
# The game's buffers

(defn- line-end [buf] [(dec (b/line-count buf)) (b/line-length buf (dec (b/line-count buf)))])

(defn- say
  "Add a line to the game buffer, and show it on the display."
  [ed game text]
  (def buf (game :buffer))
  (def text (string/trim text))
  (unless (empty? text)
    (put buf :read-only false)
    (def end (line-end buf))
    (b/goto buf end)
    (unless (and (= 0 (in end 0)) (= 0 (in end 1))) (b/insert buf [10]))
    (b/insert buf (n/utf8-decode text))
    (put buf :read-only true)
    (b/forget-undo buf)
    (array/push (game :said) text)
    (message ed text)))

(defn- map-lines
  "The map as lines of text, trailing spaces dropped."
  [game]
  (seq [row :in (game :map)]
    (string/trimr (string/from-bytes ;row))))

(defn- redraw-map
  "Write the map into its buffer, with the cursor on you."
  [game]
  (when-let [buf (game :map-buffer)]
    (def lines (map-lines game))
    (put buf :lines (map |(n/utf8-decode $) lines))
    (def [x y] (or (game :hero) [0 0]))
    (b/goto buf [(max 0 (min y (dec (b/line-count buf))))
                 (max 0 (min x (b/line-length buf (max 0 (min y (dec (b/line-count buf)))))))])))

(def- status-order
  [["dungeon-level" ""] ["hitpoints" "HP "] ["hitpoints-max" "/"] ["power" ", Pw "] ["power-max" "/"]
   ["armor-class" ", AC "] ["experience-level" ", Xp "] ["gold" ", "] ["time" ", T "]])

(defn status-text
  "The status in a line: level, hit points, power, armour, experience,
  gold, turns, then hunger, burden and conditions."
  [game]
  (def st (game :status))
  (def out @"")
  (each [k before] status-order
    (when-let [v (get st k)]
      (def v (string/trim v))
      (unless (empty? v)
        (buffer/push out (if (and (= k "hitpoints") (not (empty? out))) ", " "") before v))))
  (each k ["hunger" "carrying-capacity"]
    (when-let [v (get st k)] (unless (empty? (string/trim v)) (buffer/push out ", " (string/trim v)))))
  (each c (game :conditions) (buffer/push out ", " c))
  (string out))

# ------------------------------------------------------------------
# Talking to NetHack

(defn- send
  "Answer NetHack's prompt."
  [game text]
  (when-let [p (game :proc)]
    (unless (game :ended)
      (log ">>" text)
      (put game :prompt nil)
      (protect (:write (p :in) (string text "\n"))))))

(defn- menu-answer
  "The port's answer for items chosen: ((page accelerator count) ...),
  page counting earlier items with the same accelerator."
  [items chosen]
  (def parts @[])
  (each item chosen
    (def page (count |(and (= ($ :ch) (item :ch)) (< ($ :index) (item :index))) items))
    (array/push parts (string/format "(%d %d -1)" page (item :ch))))
  (string "(" (string/join parts " ") ")"))

(defn- typed-char
  "The character a typed cell stands for, in computer braille."
  [buf ev]
  (def m (ev :dots))
  (cond
    (= m 0) " "
    (get (n/louis-back-translate (setting buf :code-table) (n/utf8-encode [(cells/cell->cp m)])) :text)))

(defn- item-line
  "A menu item's line: its letter, a + if it's marked, its text."
  [item]
  (string (if (item :ch) (string (string/from-bytes (item :ch)) " - ") "")
          (if (item :marked) "+ " "")
          (item :text)))

(defn- menu-key-handler
  "Typed keys in a menu: an item's letter picks or marks it; return is
  done; q (when no item has it) backs out."
  [game buf]
  (fn [ed ev]
    (when (= (ev :kind) :dots)
      (fn [ed]
        (def menu (buf :menu))
        (def items (filter |($ :ch) (menu :items)))
        (def m (ev :dots))
        (cond
          (= m (cells/dots "8"))
          (let [here (get-in buf [:items (buf :line)])
                marked (filter |($ :marked) items)
                chosen (cond (= (menu :how) "pick-none") @[]
                             (not (empty? marked)) marked
                             (and here (here :ch)) @[here]
                             @[])]
            # Answered before closing, so closing has nothing to answer.
            (send game (menu-answer items chosen))
            (remove-buffer ed buf))
          (let [c (typed-char buf ev)
                item (find |(= ($ :ch) (get c 0)) items)]
            (cond
              (and item (= (menu :how) "pick-one"))
              (do (send game (menu-answer items [item])) (remove-buffer ed buf))
              (and item (= (menu :how) "pick-any"))
              (do (put item :marked (not (item :marked)))
                  (put-in buf [:lines (index-of item (menu :items))] (n/utf8-decode (item-line item)))
                  (message ed (string (if (item :marked) "marked " "unmarked ") (item :text))))
              (= c "q")
              (do (send game "()") (remove-buffer ed buf))
              (message ed (string "no item " c)))))))))

(defn- show-menu
  "A menu NetHack wants answered: a buffer of its items."
  [ed game id how]
  (def menu (get-in game [:menus id] @{:items @[] :text @[]}))
  (put menu :how how)
  (def items (if (empty? (menu :items))
               (map |@{:text $} (menu :text))
               (menu :items)))
  (put menu :items items)
  (each [i item] (pairs items) (put item :index i))
  (def buf (list-buffer ed (or (menu :prompt) "menu") items item-line (fn [ed item] nil)))
  (put buf :menu menu)
  (put buf :key-handler (menu-key-handler game buf))
  # Backing out with spc+123456 or closing it is no choice.
  (put buf :on-close (fn [] (when (= (game :prompt) "menu") (send game "()"))))
  (message ed (or (menu :prompt) (if (= how "pick-none") "return when done" "type a letter, or return"))))

(defn- show-text
  "A text window, shown until you're done with it."
  [ed game id]
  (def menu (get-in game [:menus id] @{:items @[] :text @[]}))
  (def lines (if (empty? (menu :text)) (map |($ :text) (menu :items)) (menu :text)))
  (def buf (text-buffer ed "nethack text" (string/join lines "\n")))
  (put buf :key-handler
       (fn [ed ev]
         (when (= (ev :kind) :dots)
           (fn [ed] (remove-buffer ed buf)))))
  (put buf :on-close (fn [] (when (= (game :prompt) "dummy") (send game ""))))
  (message ed "any letter, or return, when you're done"))

(defn- ask-line
  "A line NetHack wants typed, asked at Dot's prompt."
  [ed game question]
  (start-command ed
    (fn []
      (def answer (try (read-string ed (string/trim question) (ed-setting ed :code-table))
                    ([_] "\e")))
      (send game answer))))

(defn- choose-extended
  "NetHack's extended commands, to pick one by name."
  [ed game names]
  (start-command ed
    (fn []
      (def answer (try (string/trim (read-string ed "#" (ed-setting ed :code-table) (fn [_] (keys names))))
                    ([_] nil)))
      (send game (string (get names answer -1))))))

(defn- apply-form
  "Act on one form from NetHack."
  [ed game name args]
  (def buf (game :buffer))
  (case name
    "message" (say ed game (get args 1 ""))
    "message-nohistory" (say ed game (get args 1 ""))
    "raw-print" (say ed game (get args 0 ""))
    "raw-print-bold" (say ed game (get args 0 ""))
    "print-glyph"
    (let [[x y _ _ _ ch] args]
      (when (and (< y (length (game :map))) (< x 80) ch)
        (put-in game [:map y x] ch)))
    "clear-map" (put game :map (seq [_ :range [0 21]] (array/new-filled 80 32)))
    "curs" (put game :hero [(get args 0 0) (get args 1 0)])
    "status-update" (put-in game [:status (get args 0)] (get args 1 ""))
    "status-condition-update"
    (put game :conditions (map |(string/ascii-lower (string/replace "condition-" "" (string $))) (or (get args 0) [])))
    "start-menu" (put-in game [:menus (get args 0)] @{:items @[] :text @[]})
    "add-menu"
    (let [[id _ _ ch _ _ text] args]
      (def menu (get-in game [:menus id]))
      (when menu (array/push (menu :items) @{:ch (when (and ch (> ch 0)) ch) :text text})))
    "menu-putstr"
    (let [[id _ text] args]
      (unless (get-in game [:menus id]) (put-in game [:menus id] @{:items @[] :text @[]}))
      (array/push (get-in game [:menus id :text]) (or text "")))
    "end-menu" (when-let [menu (get-in game [:menus (get args 0)])]
                 (unless (empty? (get args 1 "")) (put menu :prompt (get args 1))))
    "create-text-window" (put-in game [:menus (get args 0)] @{:items @[] :text @[]})
    "create-menu-window" (put-in game [:menus (get args 0)] @{:items @[] :text @[]})
    "destroy-menu" (put-in game [:menus (get args 0)] nil)
    "select-menu" (put game :pending [:menu (get args 0) (string (get args 1))])
    "display-menu" (put game :pending [:text (get args 0)])
    "yn-function" (do (say ed game (get args 0 "")) (put game :pending [:yn (get args 2 0)]))
    "ask-direction" (do (say ed game (get args 0 "")) (put game :pending [:direction]))
    "getlin" (put game :pending [:line (get args 0 "")])
    "askname" (put game :pending [:name])
    "get-ext-cmd"
    (put game :pending [:extended (tabseq [pair :in (get args 0 [])
                                            :when (and (indexed? pair) (= 3 (length pair)))]
                                     (in pair 0) (in pair 2))])
    "end" (say ed game "The game is over.")
    "exit-nhwindows" (do (unless (empty? (get args 0 "")) (say ed game (get args 0))) (put game :ended true))
    nil))

(defn- answer-prompt
  "NetHack is waiting at `asked`: answer it, or wait for you."
  [ed game asked]
  (put game :prompt asked)
  (def pending (game :pending))
  (put game :pending nil)
  (case asked
    "command" (redraw-map game)
    "menu" (if (= :menu (get pending 0)) (show-menu ed game (in pending 1) (in pending 2)) (send game "()"))
    "dummy" (if (= :text (get pending 0))
              (let [menu (get-in game [:menus (in pending 1)])]
                (if (and menu (or (not (empty? (menu :text))) (not (empty? (menu :items)))))
                  (show-text ed game (in pending 1))
                  (send game "")))
              # "--More--": everything is in the game buffer already.
              (send game ""))
    "string" (case (get pending 0)
               :line (ask-line ed game (in pending 1))
               :name (send game (setting (game :buffer) :nethack/name))
               (send game ""))
    "number" (case (get pending 0)
               :yn (put game :yn-default (in pending 1))
               :extended (choose-extended ed game (in pending 1))
               nil)
    "direction" nil
    nil))

(defn- take-output
  "Lines of NetHack's output, and a prompt at the end, if it's waiting."
  [ed game chunk]
  (def pending (game :pending-text))
  (buffer/push pending chunk)
  (while (def i (string/find "\n" pending))
    (def line (string/slice pending 0 i))
    (def rest (buffer/slice pending (inc i)))
    (buffer/clear pending)
    (buffer/push pending rest)
    (log "<<" line)
    # A form can run over several lines, where a string has a newline in
    # it: gather lines until it's whole.
    (def form (game :form-text))
    (when (or (not (empty? form)) (string/has-prefix? "(" line))
      (unless (empty? form) (buffer/push form "\n"))
      (buffer/push form line)
      (def p (parser/new))
      (parser/consume p (janet-text form))
      (unless (= :pending (parser/status p))
        (def text (string form))
        (buffer/clear form)
        (when-let [[name args] (read-form text)]
          (apply-form ed game name args)))))
  (when-let [[asked] (peg/match '(* (<- (some (range "az"))) "> " -1) pending)]
    (buffer/clear pending)
    (log "<<" (string asked ">"))
    (answer-prompt ed game asked)))

(defn- finish [ed buf why]
  (def game (buf :game))
  (unless (game :finished)
    (put game :finished true)
    (put game :ended true)
    (say ed game why)))

(defn- start-game [ed buf]
  (def game (buf :game))
  (def dir (game-dir))
  (unless (os/stat (string dir "/nethack"))
    (error (string "NetHack isn't installed in " dir "; make nethack and make install in dot-nethack")))
  (def opts (options-file))
  (unless (os/stat opts)
    (os/mkdir (path/dirname opts))
    (spit opts default-options))
  (def proc (os/spawn [(string dir "/nethack") "-u" (setting buf :nethack/name)]
                      :pe {:in :pipe :out :pipe :err :pipe :cd dir
                           "HOME" (os/getenv "HOME") "PATH" (os/getenv "PATH")
                           "NETHACKOPTIONS" opts}))
  (put game :proc proc)
  (ev/spawn
    (while true
      (def chunk (ev/read (proc :out) 65536))
      (unless chunk
        (post ed (fn [ed] (finish ed buf "NetHack has ended.")))
        (break))
      (post ed (fn [ed] (take-output ed game chunk))))))

(defn- stop-game [game]
  (when-let [p (game :proc)]
    (put game :proc nil)
    (put game :ended true)
    (protect (:close (p :in)))
    (protect (os/proc-kill p true))))

# ------------------------------------------------------------------
# Playing

(defn- game-key-handler
  "Typed keys go to the game: as a command, an answer, or a direction."
  [ed ev]
  (def buf (current ed))
  (def game (buf :game))
  (when (and game (= (ev :kind) :dots))
    (fn [ed]
      (def m (ev :dots))
      (def c (typed-char buf ev))
      (cond
        (game :ended) (message ed "the game has ended; nethack/play starts again")
        (= (game :prompt) "command")
        (cond
          (and (>= (get c 0 0) (chr "0")) (<= (get c 0 0) (chr "9")))
          (do (buffer/push (game :count) c) (message ed (string "count " (game :count))))
          # #: the extended commands, and the rest, by name.
          (= c "#") (call-command ed :nethack/command)
          (if-let [cmd (key-commands c)]
            (do (send game (string cmd " " (if (empty? (game :count)) "1" (game :count))))
                (buffer/clear (game :count)))
            (message ed (string "no command on " c))))
        (= (game :prompt) "number")
        (send game (string (cond (= m (cells/dots "8")) (or (game :yn-default) 13)
                                 (= m (cells/dots "7")) 27
                                 (get c 0 32))))
        (= (game :prompt) "direction")
        (send game (get directions c ""))
        (message ed "the game is busy")))))

(defn- new-game-buffer [ed]
  (def buf (b/new :name "nethack" :mode :nethack :read-only true))
  (put buf :game @{:buffer buf :map (seq [_ :range [0 21]] (array/new-filled 80 32))
                   :status @{} :conditions @[] :menus @{} :said @[] :count @""
                   :pending-text @"" :form-text @""})
  (put buf :key-handler game-key-handler)
  (put buf :on-close (fn [] (stop-game (buf :game))))
  buf)

(defn play
  "Play NetHack: carry on with the game playing, or start (or restore)
  one."
  [ed]
  (if-let [playing (find |(and ($ :game) (= :nethack ($ :mode)) (not (get-in $ [:game :ended]))) (ed :buffers))]
    (do (show-buffer ed playing) playing)
    (let [buf (new-game-buffer ed)]
      (set-major-mode ed buf :nethack)
      (add-buffer ed buf)
      (start-game ed buf)
      buf)))

(defcommand nethack/play "Play NetHack, or carry on with the game you're playing." [ed]
  (play ed))

(defn- game-buffer [ed]
  (def buf (current ed))
  (def owner (or (buf :game-buffer) buf))
  (unless (owner :game) (error "this isn't a NetHack game"))
  owner)

(defcommand nethack/map "Show the map, the cursor on you; again, back to the messages." [ed]
  (def buf (game-buffer ed))
  (def game (buf :game))
  (if (= (current ed) (game :map-buffer))
    (show-buffer ed buf)
    (do
      (unless (and (game :map-buffer) (index-of (game :map-buffer) (ed :buffers)))
        (def m (b/new :name "nethack map" :mode :nethack-map :read-only true))
        (put m :game-buffer buf)
        (put m :game game)
        (put m :key-handler game-key-handler)
        (put game :map-buffer m)
        (set-major-mode ed m :nethack-map)
        (add-buffer ed m))
      (redraw-map game)
      (show-buffer ed (game :map-buffer)))))

(defcommand nethack/command "Send NetHack a command by name: kick, pray, loot..." [ed]
  (def game ((game-buffer ed) :game))
  (unless (= (game :prompt) "command") (error "the game isn't waiting for a command"))
  (def name (string/trim (read-string ed "command:" (ed-setting ed :code-table) (fn [_] named-commands))))
  (unless (index-of name named-commands) (error (string "no command " name)))
  (send game (string name " 1")))

(defn- where [ed buf]
  (when-let [game (buf :game)]
    (string/join (filter |(not (empty? $))
                         [(status-text game)
                          (cond (game :ended) "ended"
                                (= (game :prompt) "command") ""
                                (= (game :prompt) "number") "waiting for an answer"
                                (= (game :prompt) "direction") "waiting for a direction"
                                "busy")])
                 ", ")))

(defmode nethack "NetHack: its messages, and your keys go to the game."
  :parent :text :title "NetHack"
  :info where
  :settings {:wrap :lines}
  :mode-keys {"134" :nethack/map          # m
              "14" :nethack/command})     # c

(defmode nethack-map "NetHack's map, in computer braille, the cursor on you."
  :parent :program :title "NetHack map"
  :info where
  :mode-keys {"134" :nethack/map
              "14" :nethack/command})

(register-application "nethack" :nethack/play)
