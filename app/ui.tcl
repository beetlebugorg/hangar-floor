# SPDX-License-Identifier: MIT
#
# The start of the app and its interface with the page: the variables that
# the page sets, the theme, the fonts, the styles, the defaults, the safe
# data (fclean), and the line protocol to the page (tojs).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# The status page, version 3: a ztk app that fills the page. The page gives the
# data as a Tcl script that sets the variables below and then calls
# `refresh`. It sends that script again each time the data changes.
#   ::DARK       1 for the dark theme (set one time, before this script)
#   ::TITLE      the heading text ("" gives "Hangar Floor")
#   ::REPOS      the short names of the repos, in order (crate colors, links)
#   ::TZLABEL    the short name of the time zone of the times, such as "ET"
#   ::SEATS      a dict: a seat of the floor (L M W) -> its label
#   ::READONLY   1 when the page cannot save answers and messages
#   ::ROTEXT     the words of a read-only page about where answers work
#                ("" gives the words of the Claude artifact)
#   ::UPDATED    the text of the time stamp
#   ::NOW        a dict: test (a list of texts)
#   ::QUEUE      a dict: the name of a session -> a list of {state text}
#   ::THEMES     the names of the themes of the plan, in order
#   ::PLAN       a list of dicts: th, s (done now next week later), d, who, t
#   ::RIVER      a list of dicts: time, day, hour, kind, refs, head, body
#   ::QUESTIONS  a list of dicts: id, from, time, text, options, answer
#   ::INBOX      a list of dicts: time, from, text, reply
#   ::SHARE      1 for the read-only floor to share (set before this
#                script): only the floor shows, the owner's side is gone,
#                and the app sends no answer and no message. Default 0.
#   ::FLOOR      a dict: prs (a list of dicts: repo n who stage t since_s
#                note), issues (repo n t), dock, lamps (gate ci), lamp_notes
#                (gate ci), milestones (repo -> number), release, shift
#                (work_end qa_end work_end_s qa_end_s work_end_et qa_end_et),
#                talk (from to text at_et kind), work (W M L: the item in
#                work), status, sky (the sun at the place of the page, and
#                place: its name), weather, release_state, board (custom
#                rows of the flip board: label value), snapshot (the time
#                of a snapshot, or ""), now, now_et
# The motion of the floor: see "the motion" near the end. It moves from
# the time of the frames, draws no frame while nothing moves, and never
# stops for a loss of focus.
# The app talks to the page with lines that start with "@@": the page reads
# the JSON after the mark (an answer to a question, or a message).
package require Tk
# The settings of the project. An older page sets none of these.
foreach v {REPOS TITLE TZLABEL SEATS} { if {![info exists ::$v]} { set ::$v {} } }
if {![info exists ::READONLY] || ![string is boolean -strict $::READONLY]} { set ::READONLY 0 }
if {![info exists ::ROTEXT]} { set ::ROTEXT "" }
proc ftitle {} { floor::model::title $::TITLE }
wm title . [ftitle]

if {$::DARK} {
    array set C {bg #14130f card #211f1a ink #f4f0e6 soft #c4bdaa rule #454034 sel #2b2820
        merged #9fd6a9 problem #f5a698 fixed #93dcd6 decision #abc4f2 design #cfb5ee you #ecc877 release #f2b886 note #c4bdaa
        t-release #36261a t-note #2a2822 t-merged #1f2e22 t-problem #3a211d t-fixed #17302e t-decision #1d2638 t-design #2a2238 t-you #33290f}
} else {
    array set C {bg #f6f2e7 card #fffdf8 ink #17150f soft #4a4539 rule #cfc5ad sel #ece4cf
        merged #22592e problem #992a1f fixed #155a5a decision #17306a design #4f3480 you #7a4d00 release #8a4a12 note #4a4539
        t-release #f4e2d0 t-note #ece6d8 t-merged #e3eddc t-problem #f3ddd6 t-fixed #d9ebe8 t-decision #dde4f0 t-design #e8e0f2 t-you #f3e6c4}
}
array set LABEL {merged MERGED problem PROBLEM fixed FIXED decision DECISION design {IN WORK} you {FOR YOU} release RELEASE note NOTE}
# The kind of a river entry: a known kind, else "note". A value of the
# data is never a key of an array or a dict without such a check.
interp alias {} rk {} floor::model::kind
# The data of the page, made safe before any drawing: each list keeps only
# dicts, each dict gets each key that the app reads (empty when missing),
# and a river entry gets a known kind. A bad entry is dropped, never an
# error that stops the page.
proc fclean {} {
    set d [dict create]
    foreach v {RIVER PLAN QUESTIONS INBOX THEMES NOW QUEUE FLOOR} { dict set d $v [set ::$v] }
    dict for {v value} [floor::model::clean $d] { set ::$v $value }
}
set HORIZON {now {IN WORK NOW} next NEXT week {THIS WEEK} later LATER}

set fam [font actual TkDefaultFont -family]
set mono [font actual TkFixedFont -family]
font create FT -family $fam -size 22 -weight bold
font create FH -family $fam -size 15 -weight bold
font create FB -family $fam -size 13
font create FBB -family $fam -size 13 -weight bold
font create FS -family $fam -size 11 -weight bold
# The small print of the tags on the benches.
font create FX -family $fam -size 9 -weight bold
font create FM -family $mono -size 12

. configure -background $C(bg)
ttk::style configure TFrame -background $C(bg)
ttk::style configure TLabel -background $C(bg) -foreground $C(ink) -font FB
ttk::style configure Soft.TLabel -foreground $C(soft) -font FM
ttk::style configure Title.TLabel -font FT
ttk::style configure Card.TFrame -background $C(card)
ttk::style configure Card.TLabel -background $C(card) -foreground $C(ink) -font FB
ttk::style configure CardBold.TLabel -background $C(card) -foreground $C(ink) -font FBB
ttk::style configure CardSoft.TLabel -background $C(card) -foreground $C(soft) -font FB
ttk::style configure CardMono.TLabel -background $C(card) -foreground $C(soft) -font FM
ttk::style configure CardHead.TLabel -background $C(card) -foreground $C(soft) -font FS
ttk::style configure TNotebook -background $C(bg)
ttk::style configure TNotebook.Tab -font FB
ttk::style configure Treeview -background $C(card) -fieldbackground $C(card) -foreground $C(ink) -font FB -rowheight 32
ttk::style configure Treeview.Heading -font FS

foreach v {UPDATED NOW QUEUE THEMES PLAN RIVER QUESTIONS INBOX FLOOR} { if {![info exists ::$v]} { set ::$v {} } }
if {![info exists ::SHARE] || ![string is boolean -strict $::SHARE]} { set ::SHARE 0 }
# True when the floor is on the screen: always on the shared floor.
proc floorshown {} { expr {$::SHARE || [.nb select] eq ".nb.floor"} }
set ::filter all
set ::query ""
set ::sel 0
set ::shown {}
set ::say ""
array set ::open {}
array set ::ypos {}
array set ::ans {}

proc plain {s} { return [string map {<code> "" </code> ""} $s] }
proc json {s} {
    return "\"[string map [list \\ \\\\ \" \\\" \n \\n \r \\r \t \\t] $s]\""
}
proc tojs {op args} {
    set parts [list "\"op\":[json $op]"]
    foreach {k v} $args { lappend parts "[json $k]:[json $v]" }
    puts "@@{[join $parts ,]}"
}
proc clear {w} { foreach ch [winfo children $w] { destroy $ch } }
proc openq {} {
    if {$::SHARE} { return 0 }
    set n 0
    foreach q $::QUESTIONS { if {[dict get $q answer] eq ""} { incr n } }
    return $n
}
