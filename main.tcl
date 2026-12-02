# SPDX-License-Identifier: BSD-2-Clause
#
# The program `hangar-floor`: the tools of the skill in one file, with
# the Tcl runtime inside. A machine with this program needs no tclsh.
#
#   hangar-floor install ?--project? ?DIR?   put the skill into a skills folder
#   hangar-floor site DIR                    write the status page to DIR
#   hangar-floor serve ?DIR? ?PORT?          serve the status page on this machine
#   hangar-floor gate ?options?              run tools/gate.tcl of the current project
#   hangar-floor milestones create|shift|list ...
#   hangar-floor version
#
# The tools are the files of the skill. This script only chooses one.

set here [file dirname [info script]]
set skill [file join $here skills hangar-floor]
set assets [file join $skill assets]
set version 0.2.0

proc usage {chan} {
    puts $chan "usage: hangar-floor COMMAND ?arguments?

  install ?--project? ?DIR?   Put the skill into the skills folder of Claude Code.
                              The default is ~/.claude/skills. --project uses
                              .claude/skills of the current folder. DIR is a
                              skills folder of your choice.
  site DIR                    Write the status page to the new folder DIR.
  serve ?DIR? ?PORT?          Serve a folder on 127.0.0.1 (default: the status page
                              with its sample data, port 8000).
  gate ?options?              Run tools/gate.tcl of the current project. The options
                              are those of the gate: --logs DIR, --list, --only A,B,
                              --skip A,B, --stop.
  milestones create|shift|list ...
                              Make one milestone for each day, move open issues
                              forward, or list the open milestones. It needs gh.
  version                     Print the version.

This program starts other programs (gh, and each check of your gate), so it
has the full power of your user account."
}

# Copies a folder of the program to the disk, file by file.
proc copyTree {from to} {
    file mkdir $to
    foreach p [lsort [glob -nocomplain -directory $from -- *]] {
        set dst [file join $to [file tail $p]]
        if {[file isdirectory $p]} {
            copyTree $p $dst
        } else {
            # The mode comes from fconfigure: `open FILE rb` reads a file
            # of the program as text in ztcl 1.0.0-beta.7 (issue 1178).
            set in [open $p]
            set out [open $dst w]
            fconfigure $in -translation binary
            fconfigure $out -translation binary
            fcopy $in $out
            close $in
            close $out
        }
    }
}

# A program of ztcl starts each other program with no environment of the
# user today (ztcl issue 1179). gh then finds no login, and the checks
# of a gate find no tools. Until ztcl has a key for that, these two
# commands say so and name the way that works.
proc needEnv {name script} {
    if {[catch {exec sh -c {test -n "$HOME"}}]} {
        puts stderr "hangar-floor: `$name` needs the environment of your user for the programs that it starts."
        puts stderr "This build cannot give it yet. Use a tclsh for now:  tclsh $script"
        exit 1
    }
}

set cmd [lindex $argv 0]
set argv [lrange $argv 1 end]
switch -- $cmd {
    install {
        set dir ""
        foreach a $argv {
            if {$a eq "--project"} { set dir [file join [pwd] .claude skills] } else { set dir $a }
        }
        if {$dir eq ""} {
            if {![info exists env(HOME)] && ![info exists env(USERPROFILE)]} {
                puts stderr "hangar-floor: no home folder; give the skills folder: hangar-floor install DIR"
                exit 1
            }
            set home [expr {[info exists env(HOME)] ? $env(HOME) : $env(USERPROFILE)}]
            set dir [file join $home .claude skills]
        }
        set to [file join $dir hangar-floor]
        if {[file exists $to]} {
            puts stderr "hangar-floor: $to exists. Remove it first, so no old file stays."
            exit 1
        }
        copyTree $skill $to
        puts "The skill is in $to"
        puts "Start Claude Code in your project and say: Set up Hangar Floor for this project."
    }
    site {
        if {[llength $argv] != 1} { usage stderr; exit 2 }
        set to [lindex $argv 0]
        if {[file exists $to]} {
            puts stderr "hangar-floor: $to exists. Give a new folder."
            exit 1
        }
        copyTree [file join $assets site] $to
        puts "The status page is in $to. It reads data.json of that folder."
    }
    serve {
        source [file join $assets serve.tcl]
    }
    gate {
        set gate [file join [pwd] tools gate.tcl]
        if {![file exists $gate]} {
            puts stderr "hangar-floor: no tools/gate.tcl in this folder. The skill makes it from its template at the setup."
            exit 1
        }
        needEnv gate tools/gate.tcl
        set argv0 $gate
        source $gate
    }
    milestones {
        needEnv milestones "skills/hangar-floor/assets/milestones.tcl (in your skills folder)"
        source [file join $assets milestones.tcl]
    }
    version - --version {
        puts "hangar-floor $version"
    }
    help - --help - -h {
        usage stdout
    }
    default {
        usage stderr
        exit 2
    }
}
