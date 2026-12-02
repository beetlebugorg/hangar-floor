# SPDX-License-Identifier: MIT
#
# The timeline of an exchange of talk, as pure functions. A message or a
# file goes from one seat to another seat or to all, one time, when its
# entry is new. The frames are at thirty a second: the sender turns and
# marks (to fly0), the token flies (fly0 to fly1), the receiver takes it
# (to end), and the bubbles hold the text (to hold). A seat that is off,
# or not on the floor, takes no part.

namespace eval floor::exchange {
    namespace export frames cast phase
    variable FRAMES {msg,fly0 8 msg,fly1 32 msg,end 48 msg,hold 138 file,fly0 14 file,fly1 38 file,end 54 file,hold 144}
}

# The frame table as a flat list for `array set`: kind,name -> frame.
proc floor::exchange::frames {} {
    variable FRAMES
    return $FRAMES
}

# The receivers of an entry from a seat to a seat or "all", with present
# the seats that can take part. An empty list: the entry does not play.
proc floor::exchange::cast {from to present} {
    if {$from ni $present} { return {} }
    if {$to ne "all" && $to ni $present} { return {} }
    set out {}
    foreach o [expr {$to eq "all" ? {W M L} : [list $to]}] {
        if {$o ne $from && $o in $present} { lappend out $o }
    }
    return $out
}

# The phase of an exchange of a kind (msg or file) at frame t: mark, fly,
# land, hold, or done. With reduced motion the whole exchange is a hold
# of 90 frames.
proc floor::exchange::phase {kind t {reduced 0}} {
    variable FRAMES
    set f [dict create {*}$FRAMES]
    if {$reduced} { return [expr {$t < 90 ? "hold" : "done"}] }
    if {$t < [dict get $f $kind,fly0]} { return mark }
    if {$t < [dict get $f $kind,fly1]} { return fly }
    if {$t < [dict get $f $kind,end]} { return land }
    if {$t < [dict get $f $kind,hold]} { return hold }
    return done
}
