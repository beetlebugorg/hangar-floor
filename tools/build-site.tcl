# SPDX-License-Identifier: BSD-2-Clause
#
# Builds the doc site into a folder:
#
#   ztcl --allow file,channels --tclsh tools/build-site.tcl OUT
#
# Each page comes from one Markdown file. The pages of docs/ are written
# for a person. The pages of the gate, the milestones, the release, the
# briefs, the data format, and the faults come from the files of the
# skill, so the site and the skill never differ. The status page with
# its sample data goes to demo/.
#
# The Markdown reader is in this file. It reads what the pages use:
# headings, paragraphs, lists with levels, tables, code blocks, quotes,
# lines of HTML, and in a line: code, bold, italic, and links.

set root [file dirname [file dirname [file normalize [info script]]]]
set skill [file join $root skills hangar-floor]
set ref [file join $skill references]
set repoURL https://github.com/beetlebugorg/hangar-floor

# source, output name, group, title in the menu
set pages [list \
    [file join $root docs index.md] index.html "" Home \
    [file join $root docs install.md] install.html Start Install \
    [file join $root docs how-it-works.md] how-it-works.html Start "How it works" \
    [file join $ref github.md] github.html Start "GitHub access" \
    [file join $ref gate.md] gate.html "The process" "The gate" \
    [file join $ref milestones.md] milestones.html "The process" Milestones \
    [file join $ref release.md] release.html "The process" "The release" \
    [file join $ref briefs.md] briefs.html "The process" "Briefs for workers" \
    [file join $ref troubleshooting.md] troubleshooting.html "The process" "Faults and fixes" \
    [file join $skill assets site README.md] status-page.html "The status page" "The status page" \
    [file join $ref data-shapes.md] data-shapes.html "The status page" "The data format" \
    [file join $root CHANGELOG.md] changelog.html Project Changes]
foreach {src name group label} $pages { set bySource([file normalize $src]) $name }

proc slurp {path} {
    set f [open $path]
    fconfigure $f -encoding utf-8
    set text [read $f]
    close $f
    return $text
}
proc spit {path text} {
    set f [open $path w]
    fconfigure $f -encoding utf-8
    puts -nonewline $f $text
    close $f
}
proc esc {text} { string map {& &amp; < &lt; > &gt; \" &quot;} $text }

# The address of a link of a page. A link to a Markdown file of the site
# goes to its page, and a link to another file of the repo goes to GitHub.
proc href {target src} {
    global bySource root repoURL
    if {[regexp {^[a-z]+:} $target] || [string index $target 0] eq "#" || [string index $target end] eq "/"} {
        return $target
    }
    set frag ""
    regexp {^([^#]*)(#.*)$} $target -> target frag
    set path [file normalize [file join [file dirname $src] $target]]
    if {[info exists bySource($path)]} { return $bySource($path)$frag }
    return $repoURL/blob/main/[string range $path [expr {[string length $root] + 1}] end]$frag
}

# One line of text to HTML. Code spans go out first, so no other rule
# changes their text.
proc inline {text src} {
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
        set addr [href [string map {&amp; &} [string range $text {*}$u]] $src]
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

proc cells {line} {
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
proc markdown {text src} {
    set lines [split $text \n]
    set n [llength $lines]
    set out ""
    set i 0
    while {$i < $n} {
        set line [lindex $lines $i]
        if {[string trim $line] eq ""} { incr i; continue }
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
            append out "<h$h id=\"$id\">[inline $title $src]</h$h>\n"
            incr i
            continue
        }
        # A table: a line with bars, then a line of dashes.
        if {[string match "|*" [string trim $line]] && [regexp {^\s*\|?[\s:|-]+\|[\s:|-]*$} [lindex $lines [expr {$i + 1}]]]} {
            append out "<table><thead><tr>"
            foreach c [cells $line] { append out "<th>[inline $c $src]</th>" }
            append out "</tr></thead><tbody>\n"
            incr i 2
            while {$i < $n && [string match "|*" [string trim [lindex $lines $i]]]} {
                append out "<tr>"
                foreach c [cells [lindex $lines $i]] { append out "<td>[inline $c $src]</td>" }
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
                    } else {
                        append out "</li>\n"
                    }
                    append out "<li>[inline $item $src]"
                    incr i
                } elseif {[string trim $line] ne "" && [regexp {^\s+\S} $line] && ![regexp {^\s*```} $line]} {
                    # A line that continues the item.
                    append out " [inline [string trim $line] $src]"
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
            append out "<blockquote>[markdown [join $body \n] $src]</blockquote>\n"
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
        append out "<p>[inline [join $para " "] $src]</p>\n"
    }
    return $out
}

proc menu {current} {
    global pages
    set out ""
    set last ""
    foreach {src name group label} $pages {
        if {![file exists $src]} continue
        if {$group ne $last && $group ne ""} { append out "<h2>[esc $group]</h2>\n" }
        set last $group
        set cur [expr {$name eq $current ? " aria-current=\"page\"" : ""}]
        append out "<a href=\"$name\"$cur>[esc $label]</a>\n"
    }
    return $out
}

if {[llength $argv] != 1} {
    puts stderr "usage: ztcl --allow file,channels --tclsh tools/build-site.tcl OUT"
    exit 2
}
set out [file normalize [lindex $argv 0]]
file delete -force $out
file mkdir $out
set css [slurp [file join $root tools site.css]]
set logo [string trim [slurp [file join $root tools logo.svg]]]
set count 0
foreach {src name group label} $pages {
    if {![file exists $src]} continue
    set text [slurp $src]
    set title $label
    regexp -line {^# (.+)$} $text -> title
    set full [expr {$name eq "index.html" ? $title : "$title · Hangar Floor"}]
    spit [file join $out $name] "<!doctype html>
<html lang=\"en\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\">
<title>[esc $full]</title><meta name=\"description\" content=\"Hangar Floor: a Claude Code skill that runs a small team of AI coding sessions on a project, with a status page.\">
<link rel=\"icon\" href=\"data:,\"><style>$css</style></head><body>
<header><a class=\"name\" href=\"index.html\">$logo Hangar Floor</a><div class=\"right\"><a href=\"demo/\">Demo</a><a href=\"$repoURL/releases/latest\">Download</a><a href=\"$repoURL\">GitHub</a></div></header>
<div class=\"wrap\"><nav id=\"nav\"><button class=\"menu\" aria-expanded=\"false\" aria-controls=\"links\">Pages</button><div class=\"links\" id=\"links\">[menu $name]</div></nav>
<main>[markdown $text $src]</main></div>
<footer>Hangar Floor · BSD-2-Clause</footer>
<script>var n=document.getElementById(\"nav\"),b=n.querySelector(\".menu\");b.onclick=function(){var o=n.classList.toggle(\"open\");b.setAttribute(\"aria-expanded\",o)};</script>
</body></html>
"
    incr count
}
file copy [file join $skill assets site] [file join $out demo]
file delete [file join $out demo README.md]
spit [file join $out .nojekyll] ""
puts "wrote $count pages and the demo to $out"
