# SPDX-License-Identifier: MIT
#
# Colors and eases of the floor, as pure functions: a mix of two colors
# #rrggbb at a part t from 0 to 1, and an ease in and out. The drawing
# code and the sky use them; they have no state and need no Tk.

namespace eval floor::color {
    namespace export mix ease
}

# The color between a and b at t (0 gives a, 1 gives b), clamped.
proc floor::color::mix {a b t} {
    scan $a #%2x%2x%2x r1 g1 b1
    scan $b #%2x%2x%2x r2 g2 b2
    set t [expr {max(0.0, min(1.0, $t))}]
    format #%02x%02x%02x [expr {int($r1 + ($r2 - $r1) * $t)}] [expr {int($g1 + ($g2 - $g1) * $t)}] [expr {int($b1 + ($b2 - $b1) * $t)}]
}

# A cubic ease in and out of t from 0 to 1, clamped.
proc floor::color::ease {t} {
    set t [expr {max(0.0, min(1.0, $t))}]
    expr {$t < 0.5 ? 4 * $t * $t * $t : 1 - pow(-2 * $t + 2, 3) / 2}
}
