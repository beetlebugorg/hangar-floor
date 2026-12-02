# SPDX-License-Identifier: MIT
#
# A Markdown reader with no host access. It reads what the pages of the
# doc site use: headings, paragraphs, lists with levels, tables, code
# blocks, quotes, lines of HTML, and in a line: code, bold, italic, and
# links. A line that is one HTML comment, such as "<!-- run -->" (a mark
# for the test of the examples), is left out.
#
#   hangar::markdown::render TEXT ?LINK?
#
# LINK is a command prefix. The reader calls it with the address of each
# link and uses its result, so the caller decides where a link goes.

namespace eval hangar::markdown {
    namespace export render esc
}

proc hangar::markdown::esc {text} { string map {& &amp; < &lt; > &gt; \" &quot;} $text }

# One line of text to HTML. Code spans go out first, so no other rule
# changes their text.
proc hangar::markdown::inline {text link} {
    set codes {}
    set out ""
    while {[regexp -indices {`([^`]+)`} $text all inner]} {
        append out [string range $text 0 [expr {[lindex $all 0] - 1}]] \x01[llength $codes]\x02
        lappend codes [string range $text {*}$inner]
        set text [string range $text [expr {[lindex $all 1] + 1}] end]
    }
    set text [esc $out$text]
    # A link: [text](address). The address has no space.
    set done ""
    while {[regexp -indices {\[([^\]]+)\]\(([^)\s]+)\)} $text all t u]} {
        append done [string range $text 0 [expr {[lindex $all 0] - 1}]]
        set addr [string map {&amp; &} [string range $text {*}$u]]
        if {$link ne ""} { set addr [{*}$link $addr] }
        append done "<a href=\"[esc $addr]\">[string range $text {*}$t]</a>"
        set text [string range $text [expr {[lindex $all 1] + 1}] end]
    }
    set text $done$text
    regsub -all {&lt;(https?://[^&\s]+)&gt;} $text {<a href="\1">\1</a>} text
    regsub -all {\*\*([^*]+)\*\*} $text {<strong>\1</strong>} text
    regsub -all {(^|[\s(])\*([^*\s][^*]*)\*} $text {\1<em>\2</em>} text
    set i 0
    foreach c $codes {
        set text [string map [list \x01$i\x02 <code>[esc $c]</code>] $text]
        incr i
    }
    return $text
}

proc hangar::markdown::cells {line} {
    set line [string trim $line]
    set line [string trim $line |]
    set out {}
    # A bar inside a code span or after a backslash does not end a cell.
    set cell ""
    set code 0
    for {set i 0} {$i < [string length $line]} {incr i} {
        set ch [string index $line $i]
        if {$ch eq "`"} { set code [expr {!$code}] }
        if {$ch eq "\\" && [string index $line [expr {$i + 1}]] eq "|"} { append cell |; incr i; continue }
        if {$ch eq "|" && !$code} { lappend out [string trim $cell]; set cell ""; continue }
        append cell $ch
    }
    lappend out [string trim $cell]
    return $out
}

# Markdown text to HTML.
proc hangar::markdown::render {text {link ""}} {
    set lines [split $text \n]
    set n [llength $lines]
    set out ""
    set i 0
    while {$i < $n} {
        set line [lindex $lines $i]
        if {[string trim $line] eq "" || [regexp {^\s*<!--.*-->\s*$} $line]} { incr i; continue }
        # A code block.
        if {[regexp {^\s*```(\S*)} $line -> lang]} {
            set body {}
            incr i
            while {$i < $n && ![regexp {^\s*```\s*$} [lindex $lines $i]]} { lappend body [lindex $lines $i]; incr i }
            incr i
            append out "<pre><code>[esc [join $body \n]]</code></pre>\n"
            continue
        }
        if {[regexp {^(#{1,6})\s+(.*?)\s*$} $line -> marks title]} {
            set h [string length $marks]
            set id [string trim [regsub -all {[^a-z0-9]+} [string tolower $title] -] -]
            append out "<h$h id=\"$id\">[inline $title $link]</h$h>\n"
            incr i
            continue
        }
        # A table: a line with bars, then a line of dashes.
        if {[string match "|*" [string trim $line]] && [regexp {^\s*\|?[\s:|-]+\|[\s:|-]*$} [lindex $lines [expr {$i + 1}]]]} {
            append out "<table><thead><tr>"
            foreach c [cells $line] { append out "<th>[inline $c $link]</th>" }
            append out "</tr></thead><tbody>\n"
            incr i 2
            while {$i < $n && [string match "|*" [string trim [lindex $lines $i]]]} {
                append out "<tr>"
                foreach c [cells [lindex $lines $i]] { append out "<td>[inline $c $link]</td>" }
                append out "</tr>\n"
                incr i
            }
            append out "</tbody></table>\n"
            continue
        }
        # A list. The indent of an item gives its level.
        if {[regexp {^\s*([-*]|\d+\.)\s+} $line]} {
            set stack {}
            set open 0
            while {$i < $n} {
                set line [lindex $lines $i]
                if {[regexp {^(\s*)([-*]|\d+\.)\s+(.*)$} $line -> pad mark item]} {
                    set level [string length $pad]
                    set tag [expr {[string match {[-*]} $mark] ? "ul" : "ol"}]
                    while {[llength $stack] && [lindex $stack end 0] > $level} {
                        append out "</li></[lindex $stack end 1]>\n"
                        set stack [lrange $stack 0 end-1]
                    }
                    if {![llength $stack] || [lindex $stack end 0] < $level} {
                        append out "<$tag>\n"
                        lappend stack [list $level $tag]
                    } elseif {[lindex $stack end 1] ne $tag} {
                        # A list of the other kind starts at the same level.
                        append out "</li></[lindex $stack end 1]>\n<$tag>\n"
                        lset stack end [list $level $tag]
                    } else {
                        append out "</li>\n"
                    }
                    append out "<li>[inline $item $link]"
                    incr i
                } elseif {[string trim $line] ne "" && [regexp {^\s+\S} $line] && ![regexp {^\s*```} $line]} {
                    # A line that continues the item.
                    append out " [inline [string trim $line] $link]"
                    incr i
                } elseif {[string trim $line] eq "" && [regexp {^\s*([-*]|\d+\.)\s+|^\s{2,}\S} [lindex $lines [expr {$i + 1}]]] && ![regexp {^\s*```} [lindex $lines [expr {$i + 1}]]]} {
                    incr i
                } else {
                    break
                }
            }
            while {[llength $stack]} {
                append out "</li></[lindex $stack end 1]>\n"
                set stack [lrange $stack 0 end-1]
            }
            continue
        }
        if {[regexp {^\s*>\s?(.*)$} $line -> q]} {
            set body {}
            while {$i < $n && [regexp {^\s*>\s?(.*)$} [lindex $lines $i] -> q]} { lappend body $q; incr i }
            append out "<blockquote>[render [join $body \n] $link]</blockquote>\n"
            continue
        }
        # A line of HTML goes out as it is.
        if {[regexp {^\s*<(div|p|iframe|img|table|details|/)} $line]} {
            append out $line\n
            incr i
            continue
        }
        set para {}
        while {$i < $n} {
            set l [lindex $lines $i]
            if {[string trim $l] eq "" || [regexp {^\s*(```|#{1,6}\s|>|[-*]\s|\d+\.\s|\|)} $l]} break
            lappend para [string trim $l]
            incr i
        }
        append out "<p>[inline [join $para " "] $link]</p>\n"
    }
    return $out
}
