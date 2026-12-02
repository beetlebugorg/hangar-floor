# SPDX-License-Identifier: MIT
#
# The command line of the program hangar-floor, with no host access: the
# reader of the words gives a dict that says what to do, and the start
# script does it.

namespace eval hangar::cli {
    namespace export parse usage
    variable version 0.4.0
}

proc hangar::cli::usage {} {
    return "usage: hangar-floor COMMAND ?arguments?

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
  tick ?--file tick.json? ?--check? ?--dry? ?--print-patch? | --init
                              The update of the coordinator: make the floor and
                              the plan from GitHub, tick.json, and the gate logs,
                              and write them to each store. It needs gh.
  data put PATH FILE | push ?options? | status
                              Put the documents of the status page on a branch
                              of the repository, one commit for each push. It
                              needs git. See data.tcl in the folder assets.
  version                     Print the version.

This program starts other programs (gh, and each check of your gate), so it
has the full power of your user account."
}

# What to do for a command line: a dict with the key `do` (install, site,
# serve, gate, milestones, data, tick, version, help, or error) and the values of
# that command. An error has the key `text`.
proc hangar::cli::parse {argv} {
    variable version
    set cmd [lindex $argv 0]
    set rest [lrange $argv 1 end]
    switch -- $cmd {
        install {
            set where home
            set dir ""
            foreach a $rest {
                if {$a eq "--project"} {
                    set where project
                } elseif {[string index $a 0] eq "-"} {
                    return [dict create do error text "install: unknown option $a"]
                } else {
                    set where dir
                    set dir $a
                }
            }
            return [dict create do install where $where dir $dir]
        }
        site {
            if {[llength $rest] != 1} { return [dict create do error text "site needs one new folder"] }
            return [dict create do site dir [lindex $rest 0]]
        }
        serve {
            if {[llength $rest] > 2} { return [dict create do error text "serve takes a folder and a port"] }
            set port [expr {[llength $rest] > 1 ? [lindex $rest 1] : 8000}]
            if {![string is integer -strict $port] || $port < 1 || $port > 65535} {
                return [dict create do error text "a port is a number from 1 to 65535, not \"$port\""]
            }
            return [dict create do serve dir [lindex $rest 0] port $port]
        }
        gate - milestones - data - tick { return [dict create do $cmd argv $rest] }
        version - --version { return [dict create do version text "hangar-floor $version"] }
        help - --help - -h { return [dict create do help] }
        "" { return [dict create do error text "give a command"] }
        default { return [dict create do error text "unknown command \"$cmd\""] }
    }
}
