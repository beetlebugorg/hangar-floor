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
#         its parent, and git push sends it without force. A question
#         with an answer of the owner on the branch keeps that answer
#         (keepsAnswer).
#
# A document path is that of the data source "GitHub branch"
# (web/github.mjs): state/main, state/plan, state/floor, or
# river|questions|inbox/NAME, with an optional ".json".

namespace eval hangar::data {
    namespace export docPath jsonish plan treeText message keepsAnswer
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

# 1 when the file of a question on the branch has an answer of the owner
# and the new file of the writer has none: the push then keeps the file
# of the branch, so a new write of a question never drops an answer that
# the owner gave on the page.
proc hangar::data::keepsAnswer {path branchText newText} {
    if {![string match */questions/* /$path]} { return 0 }
    set has {"answer"\s*:\s*"[^"]}
    expr {[regexp -- $has $branchText] && ![regexp -- $has $newText]}
}
