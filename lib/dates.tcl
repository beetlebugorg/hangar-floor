# SPDX-License-Identifier: MIT
#
# Dates of the civil calendar with no clock: a day number for each date,
# so a plan of milestones gives the same result in each run and in a
# test. The day number 0 is 1970-01-01.

namespace eval hangar::dates {
    namespace export parse dayNumber fromDayNumber format weekday
}

# The year, month, and day of a text YYYY-MM-DD, or an error.
proc hangar::dates::parse {text} {
    if {![regexp {^(\d{4})-(\d\d)-(\d\d)$} $text -> y m d]} {
        return -code error "a date is YYYY-MM-DD, not \"$text\""
    }
    scan "$y $m $d" "%d %d %d" y m d
    if {$m < 1 || $m > 12 || $d < 1 || $d > 31 || [format [fromDayNumber [dayNumber $y $m $d]]] ne $text} {
        return -code error "no such day: \"$text\""
    }
    return [list $y $m $d]
}

# The day number of a date (the algorithm of the days from a civil date).
proc hangar::dates::dayNumber {y m d} {
    if {$m <= 2} { incr y -1 }
    set era [expr {($y >= 0 ? $y : $y - 399) / 400}]
    set yoe [expr {$y - $era * 400}]
    set doy [expr {(153 * ($m + ($m > 2 ? -3 : 9)) + 2) / 5 + $d - 1}]
    set doe [expr {$yoe * 365 + $yoe / 4 - $yoe / 100 + $doy}]
    return [expr {$era * 146097 + $doe - 719468}]
}

# The year, month, and day of a day number.
proc hangar::dates::fromDayNumber {n} {
    set z [expr {$n + 719468}]
    set era [expr {($z >= 0 ? $z : $z - 146096) / 146097}]
    set doe [expr {$z - $era * 146097}]
    set yoe [expr {($doe - $doe / 1460 + $doe / 36524 - $doe / 146096) / 365}]
    set doy [expr {$doe - (365 * $yoe + $yoe / 4 - $yoe / 100)}]
    set mp [expr {(5 * $doy + 2) / 153}]
    set d [expr {$doy - (153 * $mp + 2) / 5 + 1}]
    set m [expr {$mp < 10 ? $mp + 3 : $mp - 9}]
    set y [expr {$yoe + $era * 400 + ($m <= 2)}]
    return [list $y $m $d]
}

# The text YYYY-MM-DD of a list of year, month, and day.
proc hangar::dates::format {ymd} {
    lassign $ymd y m d
    return [::format "%04d-%02d-%02d" $y $m $d]
}

# The English name of the day of the week of a day number.
proc hangar::dates::weekday {n} {
    return [lindex {Thursday Friday Saturday Sunday Monday Tuesday Wednesday} [expr {(($n % 7) + 7) % 7}]]
}
