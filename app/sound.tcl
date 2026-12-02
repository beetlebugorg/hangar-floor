# SPDX-License-Identifier: MIT
#
# The sounds of the work: each one is an event to the page (tojs sfx),
# with the seat and the place. The page makes the sound.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# The place of a sound: an x of the canvas as 0 (left) to 1 (right).
proc fpan {x} {
    set W [winfo width $::FC]
    if {$W < 200} { set W 780 }
    if {![string is double -strict $x]} { return 0.5 }
    format %.2f [expr {max(0.0, min(1.0, $x / double($W)))}]
}
# The sounds of the work, from the world loop (ten frames a second). Each
# one follows what the worker does in the picture: key clicks in short
# bursts at a bench (a burst every few seconds, never a steady stream), a
# pen tick at the clipboard of the QA pass, a ratchet when the coordinator
# takes the lever of the gate. A worker that is off makes no sound, and a
# quiet floor (all off) makes none.
array set ::fsk {}
set ::fsmode {}
proc fworksounds {} {
    if {!$::fsound || $::fquiet || !$::fready} return
    foreach who {W M L} {
        if {![info exists ::fwk($who)] || [fstatus $who] eq "off"} continue
        set mode [dict get $::fwk($who) mode]
        set x [dict get $::fwk($who) x]
        if {$mode eq "work"} {
            if {![info exists ::fsk($who)]} { set ::fsk($who) [expr {$::fphase + 20 + int([frand] * 60)}] }
            if {$::fphase >= $::fsk($who)} {
                lassign [dict get {W {45 70} M {70 110} L {110 160}} $who] g0 g1
                set ::fsk($who) [expr {$::fphase + $g0 + int([frand] * $g1)}]
                fsfx keys who $who x [fpan $x] n [expr {3 + int([frand] * 4)}]
            }
        } elseif {$mode eq "qa"} {
            set q [expr {($::fphase + [string first $who WML] * 11) % 40}]
            if {$q == 2 && [frand] < 0.6} { fsfx pen who $who x [fpan $x] }
        }
        set was [expr {[dict exists $::fsmode $who] ? [dict get $::fsmode $who] : ""}]
        if {$mode eq "lever" && $was ne "lever"} { fsfx ratchet who $who x [fpan $x] }
        dict set ::fsmode $who $mode
    }
}
