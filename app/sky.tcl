# SPDX-License-Identifier: MIT
#
# The light of the scene from the sun, as pure functions. The page gives
# the elevation of the real sun at the place of the page; the dark of the
# scene goes from 0 (day) through 1 (dusk) to 2 (night). The palette
# mixes three sets of colors (day, dusk, night) by the dark, and the sky
# is twenty bands from the top colors to the horizon colors, then the
# weather: grey for cloud, a cool tone for rain, pale fog low down. It uses
# floor::color and floor::model::get.

namespace eval floor::sky {
    namespace export dark palette band
    # The palettes of day, dusk (warm and dim), and night.
    variable DAY {sky0 #7ea6d6 sky1 #a8c4e4 sky2 #dcd4e2 sky3 #f4d8b0 hill #9c92bf hill2 #8076a6 pier #4b4272 wall #6d6394
        wall2 #5d5385 mach #40386a mach2 #312a56 ground #2f2748 edge #8a7fb4 shade #221c38}
    variable DUSK {sky0 #24204a sky1 #4a3366 sky2 #9a4f6e sky3 #e0885e hill #3a2c52 hill2 #2c2242 pier #211a36 wall #3a2d56
        wall2 #31264b mach #2a2044 mach2 #1f1836 ground #241b36 edge #6f5a8f shade #150f22}
    variable NIGHT {sky0 #080a1c sky1 #10142e sky2 #1a1d3e sky3 #262650 hill #141530 hill2 #0f1026 pier #0b0b1c wall #1b1a36
        wall2 #16152d mach #15142c mach2 #0f0e22 ground #0c0b1a edge #2e2c52 shade #060510}
}

# The dark of the scene from the floor data: the sun (key sky, elev) when
# there is one: night below -12 degrees, a deep blue twilight to -6, the
# dusk bands to 0, a warm low sun to 8, then day. Old data with no sky
# follows the shift (work_end_s, qa_end_s, now).
proc floor::sky::dark {floor} {
    set e [floor::model::get [floor::model::get $floor sky] elev]
    if {[string is double -strict $e]} {
        if {$e <= -12} { return 2.0 }
        if {$e <= -6} { return [expr {2.0 - 0.6 * ($e + 12) / 6.0}] }
        if {$e <= 0} { return [expr {1.4 - 0.4 * ($e + 6) / 6.0}] }
        if {$e <= 8} { return [expr {1.0 - 0.75 * $e / 8.0}] }
        if {$e <= 20} { return [expr {0.25 - 0.25 * ($e - 8) / 12.0}] }
        return 0.0
    }
    set p 0.0
    set sh [floor::model::get $floor shift]
    set we [floor::model::get $sh work_end_s 0]
    set qe [floor::model::get $sh qa_end_s 0]
    set now [floor::model::get $floor now 0]
    if {[string is integer -strict $we] && [string is integer -strict $qe] && [string is integer -strict $now] && $we > 0 && $qe > $we && $now > 0} {
        if {$now < $we - 13 * 3600} { set p 2.0 } \
        elseif {$now < $we - 3600} { set p 0.0 } \
        elseif {$now < $we} { set p [expr {($now - ($we - 3600)) / 3600.0}] } \
        elseif {$now < $qe} { set p [expr {1 + 0.75 * ($now - $we) / double($qe - $we)}] } \
        else { set p 2.0 }
    }
    return $p
}

# The palette at the dark p, as a dict of the color names, with dark (p),
# lampk (the lamps, 0 off to 1 on: on below about -1 degrees with a short
# ease; with no sun, on from a dark of 1.3), and lit (1 when lampk > 0).
proc floor::sky::palette {p elev} {
    variable DAY
    variable DUSK
    variable NIGHT
    set p [expr {max(0.0, min(2.0, $p))}]
    set out [dict create]
    dict for {k day} $DAY {
        if {$p <= 1} {
            dict set out $k [floor::color::mix $day [dict get $DUSK $k] [floor::color::ease $p]]
        } else {
            dict set out $k [floor::color::mix [dict get $DUSK $k] [dict get $NIGHT $k] [floor::color::ease [expr {$p - 1}]]]
        }
    }
    dict set out dark $p
    set lampk [expr {[string is double -strict $elev] ? max(0.0, min(1.0, (1.0 - $elev) / 4.0)) : ($p >= 1.3 ? 1.0 : 0.0)}]
    dict set out lampk $lampk
    dict set out lit [expr {$lampk > 0}]
    return $out
}

# The color of band k (0 at the top, 19 at the horizon) at the dark p, with
# the weather wx (a dict of floor::weather::of, or "" for none).
proc floor::sky::band {k p wx} {
    variable DAY
    variable DUSK
    variable NIGHT
    set u [expr {$k / 19.0 * 3}]
    set a [expr {min(2, int($u))}]
    set t [expr {$u - $a}]
    set b [expr {$a + 1}]
    set lerp {{pal a b t} { floor::color::mix [dict get $pal sky$a] [dict get $pal sky$b] $t }}
    if {$p <= 1} {
        set col [floor::color::mix [apply $lerp $DAY $a $b $t] [apply $lerp $DUSK $a $b $t] [floor::color::ease $p]]
    } else {
        set col [floor::color::mix [apply $lerp $DUSK $a $b $t] [apply $lerp $NIGHT $a $b $t] [floor::color::ease [expr {$p - 1}]]]
    }
    if {$wx eq ""} { return $col }
    set day [dict get $wx day]
    set cl [dict get $wx cloud]
    if {$cl > 0.3} { set col [floor::color::mix $col [floor::color::mix #262534 #b8b4c6 $day] [expr {0.8 * ($cl - 0.3) / 0.7}]] }
    if {[dict get $wx kind] in {rain storm}} { set col [floor::color::mix $col [floor::color::mix #1c2236 #8c96b4 $day] 0.18] }
    if {[dict get $wx kind] eq "fog" && $k > 8} { set col [floor::color::mix $col [floor::color::mix #383650 #d4d0dc $day] [expr {0.06 * ($k - 8)}]] }
    return $col
}
