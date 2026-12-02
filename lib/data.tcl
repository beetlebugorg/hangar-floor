# SPDX-License-Identifier: MIT
#
# The logic of the data writer (assets/data.tcl, `hangar-floor data`),
# with no host access. The writer puts the documents of the status page
# as JSON files on a branch of the repository, one commit for each push.
# It uses git plumbing only, so the work tree, the index, and the branch
# of the person stay as they are:
#
#   put   git hash-object -w FILE gives the blob; the writer keeps the
#         line "PATH SHA" in a list in the git folder.
#   push  the tree of the branch (git ls-tree -r) and the blobs of the
#         list give the files of the new tree. plan orders the folders
#         deepest first, so git mktree can make each tree after the trees
#         in it. git commit-tree makes one commit with the old head as
#         its parent, and git push sends it without force.
#
# The branch holds public data only (the decision of the owner of
# 2026-12-02): put takes only the documents of PUBLIC_DOCS, and of the
# floor only the keys of PUBLIC_FLOOR_KEYS (publicFloor); push refuses
# each other document.
#
# A document path is that of the data source "GitHub branch"
# (web/github.mjs): state/main, state/plan, state/floor, or
# river|questions|inbox/NAME, with an optional ".json".

namespace eval hangar::data {
    namespace export docPath jsonish plan treeText message publicPath topKeys publicFloor
    # The public data: the one place of the list. The branch on GitHub holds
    # only these documents, and of the floor only these keys. Questions,
    # answers, the river, the plan, main, the inbox, the token numbers, and
    # the talk between the sessions stay in the private store.
    variable PUBLIC_DOCS {state/floor.json}
    variable PUBLIC_FLOOR_KEYS {updated counts burn prs issues dock gates lamps lamp_notes milestones release release_state shift status work weather board}
}

# The file of a document path, such as state/floor.json, or "" for a bad
# path.
proc hangar::data::docPath {path} {
    if {[string match *.json $path]} { set path [string range $path 0 end-5] }
    if {[regexp {^state/(main|plan|floor)$} $path]} { return $path.json }
    if {[regexp {^(river|questions|inbox)/[A-Za-z0-9_-]{1,80}$} $path]} { return $path.json }
    return ""
}

# 1 when a text looks like one JSON object or list: the first and the
# last character other than white space are { and }, or [ and ]. The page
# checks the full syntax when it reads the file; a bad file keeps its
# last good data there.
proc hangar::data::jsonish {text} {
    set t [string trim $text]
    if {[string length $t] < 2} { return 0 }
    set pair [string index $t 0][string index $t end]
    expr {$pair eq "\{\}" || $pair eq "\[\]"}
}

# The folders of a tree, deepest first. files is a dict of path -> {mode
# sha}. The result is a list of {dir children}; dir is "" for the top, and
# each child is {file NAME MODE SHA} or {dir NAME}. A folder comes after
# each folder in it.
proc hangar::data::plan {files} {
    set kids [dict create "" {}]
    dict for {path ms} $files {
        set parts [split $path /]
        set dir ""
        foreach p [lrange $parts 0 end-1] {
            set sub [expr {$dir eq "" ? $p : "$dir/$p"}]
            if {![dict exists $kids $sub]} {
                dict set kids $sub {}
                dict lappend kids $dir [list dir $p]
            }
            set dir $sub
        }
        lassign $ms mode sha
        dict lappend kids $dir [list file [lindex $parts end] $mode $sha]
    }
    set dirs [lsort -command {apply {{a b} {
        set da [expr {$a eq "" ? 0 : [llength [split $a /]]}]
        set db [expr {$b eq "" ? 0 : [llength [split $b /]]}]
        expr {$da != $db ? $db - $da : [string compare $a $b]}
    }}} [dict keys $kids]]
    set out {}
    foreach d $dirs { lappend out [list $d [dict get $kids $d]] }
    return $out
}

# The input of git mktree for one folder: one line "MODE TYPE SHA<tab>NAME"
# for each child. made is a dict of folder -> the SHA of its tree.
proc hangar::data::treeText {dir children made} {
    set lines {}
    foreach c $children {
        if {[lindex $c 0] eq "file"} {
            lassign $c - name mode sha
            lappend lines "$mode blob $sha\t$name"
        } else {
            set name [lindex $c 1]
            lappend lines "040000 tree [dict get $made [expr {$dir eq "" ? $name : "$dir/$name"}]]\t$name"
        }
    }
    join $lines \n
}

# The message of a commit for the document paths of a push.
proc hangar::data::message {paths} {
    set names [lmap p [lsort -unique $paths] { string range $p 0 end-5 }]
    set head "Update the floor data: [join [lrange $names 0 4] {, }]"
    if {[llength $names] > 5} { append head " and [expr {[llength $names] - 5}] more" }
    return $head
}

# The file of a public document path, or "" for a path that is not a
# document or not public.
proc hangar::data::publicPath {path} {
    variable PUBLIC_DOCS
    set doc [docPath $path]
    expr {$doc in $PUBLIC_DOCS ? $doc : ""}
}

# The keys of the top object of a JSON text, each with the text of its
# value as it is: a list of key value. An error for a text that is not
# one object. The scan follows strings (with their escapes) and the depth
# of [] and {}; it checks no value inside.
proc hangar::data::topKeys {text} {
    set t [string trim $text]
    set n [string length $t]
    if {$n < 2 || [string index $t 0] ne "\{" || [string index $t end] ne "\}"} { error "not one JSON object" }
    set out {}
    set i 1
    while 1 {
        while {$i < $n && [string is space [string index $t $i]]} { incr i }
        if {[string index $t $i] eq "\}" && $i == $n - 1 && ![llength $out]} break
        if {[string index $t $i] ne "\""} { error "a key is not a string at $i" }
        set j [expr {$i + 1}]
        while {$j < $n && [string index $t $j] ne "\""} {
            if {[string index $t $j] eq "\\"} { incr j }
            incr j
        }
        if {$j >= $n} { error "a key has no end" }
        set key [string range $t [expr {$i + 1}] [expr {$j - 1}]]
        set i [expr {$j + 1}]
        while {$i < $n && [string is space [string index $t $i]]} { incr i }
        if {[string index $t $i] ne ":"} { error "no colon after the key $key" }
        incr i
        set start $i
        set depth 0
        set instr 0
        for {} {$i < $n} {incr i} {
            set c [string index $t $i]
            if {$instr} {
                if {$c eq "\\"} { incr i } elseif {$c eq "\""} { set instr 0 }
                continue
            }
            if {$c eq "\""} { set instr 1 } elseif {$c in {\{ \[}} { incr depth } elseif {$c in {\} \]}} {
                if {$depth == 0} break
                incr depth -1
            } elseif {$c eq "," && $depth == 0} break
        }
        if {$i >= $n || $instr || $depth != 0} { error "the value of $key has no end" }
        set value [string trim [string range $t $start [expr {$i - 1}]]]
        if {$value eq ""} { error "the key $key has no value" }
        lappend out $key $value
        if {[string index $t $i] eq "\}"} {
            if {$i != $n - 1} { error "text after the end of the object" }
            break
        }
        incr i
    }
    return $out
}

# The floor with only its public keys: a list of the new JSON text and the
# keys that went. A key with an escape is never public.
proc hangar::data::publicFloor {text} {
    variable PUBLIC_FLOOR_KEYS
    set keep {}
    set gone {}
    foreach {k v} [topKeys $text] {
        if {$k in $PUBLIC_FLOOR_KEYS} { lappend keep "  \"$k\": $v" } else { lappend gone $k }
    }
    list "\{\n[join $keep ",\n"]\n\}\n" $gone
}
