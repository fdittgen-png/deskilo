#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# The local test server of the town (README.md): a database with every migration of this working copy, on addresses of
# this machine only, and the web app that is walked against it.
#
#   server.sh build         builds the web app into build/web
#   server.sh start [NAME]  starts the virtual machine if it is off, then the stack NAME (one, or two for the move)
#   server.sh status [NAME] what runs, on which addresses, and what it holds in memory and on disk
#   server.sh stop [NAME]   stops the stack and keeps its data
#   server.sh settle        books only what the running town may still take; town.mjs calls it once its browser is open
#   server.sh pause         gives that booking back while the browser is closed for others
#   server.sh resume        books the browser before it is opened again after a pause; then settle
#   server.sh off           stops every stack and the virtual machine, and gives the memory back
#   server.sh copy one      a copy of the whole virtual machine while it is off, into a new folder of ~/deskilo-wt/town-copies; it holds
#                           whatever else lives in that machine too, so there is no command that brings it back
#   server.sh wipe NAME     deletes the data of the stack NAME, for a town from the beginning
#
# Nothing leaves this machine: mail is off, so an account needs no confirmation by mail, and the functions through which
# payments, filings and accounting go out are not started. Nothing is downloaded either: a container image that is missing is named and the
# start refused.
# Exit: 0 done; 2 wrong call; 3 an image is missing; 4 an address is open to other machines; 75 no room now, try later.
set -euo pipefail
cd "$(dirname "$0")/../../.."
REPO=$PWD
TOOLS=${TOWN_LANE_TOOLS:-$HOME/.claude/lane-tools}
COLIMA=${TOWN_COLIMA:-$HOME/.claude/hooks/guarded-colima.sh}
PROFILE=${COLIMA_PROFILE:-deskilo-recovery}
export DOCKER_HOST="unix://$HOME/.colima/$PROFILE/docker.sock"
# Outside of build/: whatever clears that folder would take the book and the sign-ins of the town with it, and without
# them its data cannot be gone on with. town.mjs looks in the same place.
HOME_OF_TOWN=${TOWN_HOME:-$HOME/.deskilo-town}
HELD=$HOME_OF_TOWN/holder.pid
# Where the virtual machine lies on this disk, under which name, and where its copies go.
LIMA=${TOWN_LIMA:-$HOME/.colima/_lima}
MACHINE=colima-$PROFILE
COPIES=${TOWN_COPIES:-$HOME/deskilo-wt/town-copies}
# What a walk through the screens does not need, and what could reach another machine.
LEFT_OUT=mailpit,studio,imgproxy,edge-runtime,logflare,vector,postgres-meta,supavisor,realtime

# The first port of the stack [name]; they are far from the usual ones, so that another stack of this repository is
# never mistaken for the town.
first_port() {
  case "$1" in one) echo 55320 ;; two) echo 56320 ;; *) echo "no stack named $1: one or two" >&2; exit 2 ;; esac
}

# Writes the folder of the stack [name]: the configuration of the repository with a name and ports of its own, and copies
# of the migrations and mails of this working copy; the CLI reads nothing outside the folder it is given.
configure() {
  local dir=$HOME_OF_TOWN/$1 p
  p=$(first_port "$1")
  mkdir -p "$dir/supabase"
  rm -rf "$dir/supabase/migrations" "$dir/supabase/templates"
  cp -R supabase/migrations supabase/templates "$dir/supabase/"
  sed -e "s/^project_id = .*/project_id = \"deskilo-town-$1\"/" \
    -e "s/= 54320$/= $p/" -e "s/= 54321$/= $((p + 1))/" -e "s/= 54322$/= $((p + 2))/" -e "s/= 54324$/= $((p + 4))/" \
    -e 's/^enable_confirmations = true/enable_confirmations = false/' \
    supabase/config.toml >"$dir/supabase/config.toml"
  if grep -Eq '^(shadow_)?port = 543' "$dir/supabase/config.toml"; then echo "a port of $1 was not moved" >&2; exit 1; fi
  echo "$dir"
}

machine_runs() { colima status -p "$PROFILE" >/dev/null 2>&1; }

# Books [mb] for as long as the virtual machine runs: a small process stands for it. The machine is no child of that
# process, so what it uses already counts as taken twice, in the booking and in the free memory: see settle.
hold() {
  [ -f "$HELD" ] && kill -0 "$(cat "$HELD")" 2>/dev/null && return 0
  mkdir -p "$(dirname "$HELD")"
  nohup "$REPO/tool/web/town/server.sh" _hold >/dev/null 2>&1 &
  echo $! >"$HELD"
  python3 "$TOOLS/ram.py" take town "$1" "$(cat "$HELD")" "${TOWN_WAIT_S:-1800}" || { release; exit 75; }
}
# Changes the booking of the running town to what it may still take. The old one goes first: with it in place the jobs
# that wait would keep this one waiting behind them.
# What it holds already is missing from the free memory, so only the little that it may still grow is booked.
book_again() {
  machine_runs || { echo "the virtual machine is off" >&2; exit 1; }
  release || true
  hold "$1"
}
release() { [ -f "$HELD" ] && kill "$(cat "$HELD")" 2>/dev/null; rm -f "$HELD"; }

# The images that this version of the CLI starts, read out of the program itself: it would download a missing one unasked.
images() {
  local bin
  bin=$(dirname "$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$(command -v supabase)")")
  strings -n 8 "$bin"/supabase* | sed -nE 's/^FROM (.*) AS (pg|kong|postgrest|gotrue|storage)$/\1/p' | sort -u
}

# Refuses a start that would download something; an image counts by its own name and version, whatever mirror it is from.
all_images() {
  local missing=0 image there
  there=$(docker images --format '{{.Repository}}:{{.Tag}}')
  for image in $(images); do
    grep -q "/${image#*/}$" <<<"$there" || { echo "missing image: $image" >&2; missing=1; }
  done
  [ $missing = 0 ] || { echo "nothing is downloaded without a yes: not started" >&2; exit 3; }
}

# Refuses a stack that another machine could reach: every address it listens on has to be one of this machine.
only_here() {
  local p open
  p=$(first_port "$1")
  open=$(lsof -nP -iTCP -sTCP:LISTEN | awk -v from="$p" -v to="$((p + 9))" \
    '{n = split($9, a, ":"); if (a[n] >= from && a[n] <= to && $9 !~ /^(127\.0\.0\.1|\[::1\]):/) print $9}' | sort -u)
  [ -z "$open" ] || { echo "open to other machines: $open" >&2; return 4; }
}

# Starts the virtual machine when it is off, with its memory booked first.
machine_on() {
  hold 4500
  machine_runs || "$COLIMA" start || { release; exit 75; }
}

start() {
  local dir from=$SECONDS
  dir=$(configure "$1")
  [ "$(df -g / | tail -1 | awk '{print $4}')" -ge 14 ] || { echo "less than 14 GB free: tidy up first" >&2; exit 75; }
  machine_on
  all_images
  # A network of its own, whose ports are opened on 127.0.0.1 only: by default Docker opens them to the whole network.
  docker network inspect "deskilo-town-$1" >/dev/null 2>&1 ||
    docker network create -o com.docker.network.bridge.host_binding_ipv4=127.0.0.1 "deskilo-town-$1" >/dev/null
  supabase start --network-id "deskilo-town-$1" --workdir "$dir" -x "$LEFT_OUT" >"$dir/start.log" 2>&1 || { tail -30 "$dir/start.log" >&2; exit 1; }
  # data of an earlier version of this working copy gets the migrations that have come since, whatever their numbers
  supabase migration up --include-all --local --workdir "$dir" >>"$dir/start.log" 2>&1 || { tail -30 "$dir/start.log" >&2; exit 1; }
  # the migrations leave the address of a real installation there: this one calls nobody
  docker exec -i "supabase_db_deskilo-town-$1" psql -U postgres -q -v ON_ERROR_STOP=1 <scripts/calls_nobody.sql
  # a name for the data of this stack: the book of a run belongs to it (book.mjs)
  [ -f "$dir/born" ] || python3 -c 'import uuid; print(uuid.uuid4())' >"$dir/born"
  only_here "$1" || { supabase stop --workdir "$dir" >/dev/null 2>&1; exit 4; }
  echo "stack $1 runs after $((SECONDS - from)) s"
}

# Says why the virtual machine cannot be copied now, and nothing when it can: it runs, starts, was not ended cleanly, or
# somebody has booked it or waits for it. The list of bookings has to answer, or nobody knows.
in_use() {
  local booked
  if machine_runs; then echo "the virtual machine runs"; return 0; fi
  if [ -e "$LIMA/$MACHINE/ha.pid" ] || [ -e "$LIMA/$MACHINE/vz.pid" ] || [ -e "$LIMA/_disks/$MACHINE/in_use_by" ]; then
    echo "the virtual machine starts, or was not ended cleanly"; return 0
  fi
  if [ -f "$HELD" ] && kill -0 "$(cat "$HELD")" 2>/dev/null; then echo "the town has booked the virtual machine"; return 0; fi
  booked=$(python3 "$TOOLS/ram.py" status) || { echo "the list of bookings does not answer"; return 0; }
  awk '($1 == "runs" || $1 == "waits") && $2 ~ /^(town$|.*colima|.*docker)/ {print $2 " " $1 " in the list of bookings"; exit}' <<<"$booked"
}

# The files of the machine under [folder] with their lengths, by name; nothing in them is opened.
lengths() { (cd "$1" && find "$MACHINE" "_disks/$MACHINE" ! -type d -exec stat -f '%z %N' {} + | sort -k 2); }

# Clones the two folders of the virtual machine, which holds the data of the town, into a new folder. A clone shares its
# blocks with the original until one of them changes, so it takes little room at first. Nothing is written over or deleted, also
# not a copy that went wrong: it is named and left there.
copy_machine() {
  local why to before after
  why=$(in_use); [ -z "$why" ] || { echo "not copied: $why" >&2; exit 75; }
  mkdir -p "$COPIES"; chmod 700 "$COPIES"
  [ "$(df -g "$COPIES" | tail -1 | awk '{print $4}')" -ge "${TOWN_COPY_FREE_GB:-20}" ] || { echo "not copied: less than ${TOWN_COPY_FREE_GB:-20} GB free" >&2; exit 75; }
  # on another disk cp would write every block instead of sharing it
  [ "$(stat -f %d "$COPIES")" = "$(stat -f %d "$LIMA/_disks/$MACHINE")" ] || { echo "not copied: $COPIES lies on another disk" >&2; exit 1; }
  to=$COPIES/$(date +%Y-%m-%d_%H-%M-%S)
  mkdir "$to" # refuses one that is there
  mkdir "$to/_disks"
  before=$(df -k "$COPIES" | tail -1 | awk '{print $4}')
  cp -cRp "$LIMA/$MACHINE" "$to/$MACHINE"
  cp -cRp "$LIMA/_disks/$MACHINE" "$to/_disks/$MACHINE"
  after=$(df -k "$COPIES" | tail -1 | awk '{print $4}')
  why=$(in_use); [ -z "$why" ] || { echo "$to is no good copy: $why by now" >&2; exit 1; }
  diff <(lengths "$LIMA") <(lengths "$to") >&2 || { echo "$to is no good copy: see the files above" >&2; exit 1; }
  echo "copied to $to: $(lengths "$to" | wc -l | tr -d ' ') files, each with the same length; the free room of the disk fell by $(((before - after) / 1024)) MB"
}

status() {
  local dir=$HOME_OF_TOWN/$1
  machine_runs || { echo "the virtual machine is off"; return 0; }
  supabase status --workdir "$dir" -o env 2>/dev/null | grep -E '^API_URL' || echo "stack $1 is off"
  only_here "$1" && echo "on this machine only"
  docker stats --no-stream --format '{{.Name}} {{.MemUsage}}' | grep -- "-town-$1\|_town" || true
  docker system df | sed -n 1,5p
}

case "${1:-}" in
  # One compiler, measured at 4.8 GB: without the last word a second one runs beside it, a trial for WebAssembly, and both
  # together took 7.1 GB.
  # A working copy with build/.keep is spared by what clears those folders to make room: the web app is part of the town.
  build) mkdir -p build && touch build/.keep
    python3 "$TOOLS/ram.py" run town-web 4900 "${TOWN_WAIT_S:-1800}" -- \
    flutter build web --profile --no-web-resources-cdn --pwa-strategy=none --no-wasm-dry-run ;;
  start) start "${2:-one}" ;;
  status) status "${2:-one}" ;;
  stop) supabase stop --workdir "$(configure "${2:-one}")" ;;
  settle) book_again 100 ;;
  resume) book_again 1000 ;;
  pause) release || true ;;
  off)
    for name in one two; do [ -d "$HOME_OF_TOWN/$name" ] && supabase stop --workdir "$HOME_OF_TOWN/$name" >/dev/null 2>&1 || true; done
    "$COLIMA" stop || true
    release || true ;;
  wipe) [ -n "${2:-}" ] || { echo "which stack: one or two" >&2; exit 2; }
    machine_on # the data lies in it
    supabase stop --no-backup --workdir "$(configure "$2")"
    rm -rf "$HOME_OF_TOWN/$2/born" "$HOME_OF_TOWN/$2/book.jsonl" "$HOME_OF_TOWN/$2/people" ;;
  copy) [ "${2:-}" = one ] || { echo "which stack: one; the copy is of the whole virtual machine" >&2; exit 2; }
    copy_machine ;;
  _hold) while sleep 60; do :; done ;;
  *) sed -n 5,17p "$0"; exit 2 ;;
esac
