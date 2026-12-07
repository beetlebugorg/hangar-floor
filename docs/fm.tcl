# SPDX-License-Identifier: MIT
#
# The plugin of the Hangar Floor docs site. The hook pages adds the page
# tools.html, made from the header comment of each tool of the skill
# (skills/hangar-floor/assets/NAME.tcl), so that the page cannot differ
# from the code.
# The page goes after "Try it with no GitHub", the first page of the
# group Reference. The site file gives this plugin `allow file`.
package require ztcl::markdown

proc esc {s} { string map {& &amp; < &lt; > &gt; \" &quot;} $s }

proc tools {} {
    set out "# The tools\n\nThis page has the header of each tool of the skill, as the tool has it, with each option.\n\nRun a tool with a tclsh of Tcl 8.6 or later, or with the program `hangar-floor` (`hangar-floor tick`, `hangar-floor data`).\n"
    foreach name {tick counts estimates tokens milestones data serve gate.template} {
        set body {}
        foreach line [lrange [split [fm::read skills/hangar-floor/assets/$name.tcl] \n] 1 end] {
            if {![string match "#*" $line]} break
            lappend body [regsub {^# ?} $line ""]
        }
        append out "\n## assets/$name.tcl\n\n```\n[string trim [join $body \n] \n]\n```\n"
    }
    append out "\nNext: \[the data format\](data-shapes.html).\n"
    return $out
}

proc pages {list} {
    set html [oldAnchors [ztcl::markdown html [tools] -ids 1]]
    set page [dict create src "" page tools.html group Reference label "The tools" body $html \
        description "The header of each tool of the Hangar Floor skill, with each option."]
    set out {}
    foreach p $list {
        if {[dict get $p page] eq "data-shapes.html"} { lappend out $page }
        lappend out $p
    }
    return $out
}

# A link to the folder of the tools goes to the page of the tools.
proc link {page href} {
    expr {[regexp {(^|/)skills/hangar-floor/assets/?$} $href] ? "tools.html" : ""}
}

# The anchors of the old site. The old builder made the id of a heading
# from its text: lower case, with each run of other characters as "-".
# Flight Manual follows the rule of GitHub, so "v0.4.0" is v040 and was
# v0-4-0. A heading with another old id gets an empty element with the
# old id before it, so a link to the old anchor keeps its place.
proc html {page body} { oldAnchors $body }

proc oldAnchors {body} {
    set out ""
    set at 0
    while {[regexp -start $at -indices {<h[1-6] id="([^"]*?)"[^>]*?>(.*?)(?:<a class="anchor"|</h[1-6]>)} $body all id text]} {
        set new [string range $body {*}$id]
        set t [regsub -all {<[^>]*>} [string range $body {*}$text] ""]
        set t [string map {&amp; & &lt; < &gt; > &quot; \" &#39; '} $t]
        set old [string trim [regsub -all {[^a-z0-9]+} [string tolower $t] -] -]
        append out [string range $body $at [expr {[lindex $all 0] - 1}]]
        if {$old ne "" && $old ne $new} { append out "<span id=\"$old\"></span>" }
        append out [string range $body {*}$all]
        set at [expr {[lindex $all 1] + 1}]
    }
    append out [string range $body $at end]
    return $out
}

# The site keeps raw HTML for the frame of the demo of the home page. A
# heading such as "river/<id>" has a name in angle brackets, not a tag,
# so the "<" of each heading out of a code block becomes "&lt;".
proc source {page text} {
    set out {}
    set fence 0
    foreach line [split $text \n] {
        if {[regexp {^\s*(```|~~~)} $line]} { set fence [expr {!$fence}] }
        if {!$fence && [regexp {^#{1,6} } $line]} { set line [string map {< &lt;} $line] }
        lappend out $line
    }
    join $out \n
}
