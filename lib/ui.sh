# The setup scripts' display: steps, a spinner with the running command's latest line, questions and
# the closing list. Commands' own output goes to a log, shown only when one fails. Without a
# terminal it prints plain lines. dev-setup's lib/ui.sh and media-app's bin/setup-ui.sh are the same
# file. Sourced by a script with `set -euo pipefail`; must run on the Mac's own bash 3.2, which can
# read a symbol right after a variable as part of its name: write ${BLUE}◆, with braces.
# shellcheck shell=bash

ANIMATED="" CLEAR="" BOLD="" DIM="" RED="" GREEN="" YELLOW="" BLUE="" PLAIN=""
if [ -t 1 ] && [ "${TERM:-dumb}" != dumb ]; then
  ANIMATED=1 CLEAR=$'\r\033[K'
  if [ -z "${NO_COLOR:-}" ]; then
    BOLD=$'\033[1m' DIM=$'\033[2m' RED=$'\033[31m' GREEN=$'\033[32m' YELLOW=$'\033[33m' BLUE=$'\033[36m' PLAIN=$'\033[0m'
  fi
fi

TODO=()
STEP=0 TOTAL=0 SHOWN=0 BEFORE=0
ACTIVE="" BEGAN=0 SPINNER="" KEEPER="" FAILED="" STOPPED=""
LOG="$(mktemp "${TMPDIR:-/tmp}/setup-log.XXXXXX")"
# Everything shown goes here, so it still shows while a command's output goes to the log.
exec 3>&1

# A path as people write it, with ~ for the home folder.
short() { case "$1" in "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;; *) printf '%s' "$1" ;; esac; }
has() { command -v "$1" >/dev/null 2>&1; }
interactive() { [ -t 0 ] && [ -t 1 ]; }

line() { printf '%s%s\n' "$CLEAR" "${1:-}" >&3; }
banner() { line; line "  ${BLUE}◆$PLAIN $BOLD$1$PLAIN  $DIM$2$PLAIN"; }
step() {
  STEP=$((STEP + 1)) SHOWN=0 BEFORE=${#TODO[@]}
  local count=""
  if [ "$TOTAL" -gt 0 ]; then count="  $DIM$STEP/$TOTAL$PLAIN"; fi
  line
  line "  $BOLD$1$PLAIN$count"
}
ok() { SHOWN=$((SHOWN + 1)); line "  ${GREEN}✓$PLAIN $1${2:+  $DIM$2$PLAIN}"; }
# For a step that found nothing to do.
finished() { if [ "$SHOWN" -eq 0 ] && [ "${#TODO[@]}" -eq "$BEFORE" ]; then ok "$1"; fi; }
note() { line "    $DIM$1$PLAIN"; }
# Something for a person to do, as "what: how". The closing list gives the how.
todo() { TODO+=("$1"); line "  $YELLOW!$PLAIN ${1%%: *}"; }
stop() {
  STOPPED=1
  if [ -n "$ACTIVE" ]; then settle; line "  ${RED}✗$PLAIN $ACTIVE"; fi
  line
  line "  ${RED}✗ $1$PLAIN"
  line
  exit 1
}

# Asks a question and prints the answer.
ask() {
  local answer
  printf '  %s?%s %s ' "$BLUE" "$PLAIN" "$1" >&3
  read -r answer
  printf '%s' "$answer"
}

# Asks for the computer password once, up front, and keeps it valid until the script ends: later
# prompts would be lost behind the spinner.
need_admin() {
  if [ -n "$KEEPER" ] || [ "$(id -u)" -eq 0 ]; then return; fi
  has sudo || stop "This needs sudo. As root: apt install sudo && usermod -aG sudo $(id -un), then log in again."
  if ! sudo -n -v 2>/dev/null; then
    interactive || stop "This needs your computer password: run it in a terminal."
    note "Your computer's password is needed $1."
    sudo -v -p "  $BLUE?$PLAIN Password: "
  fi
  while kill -0 $$ 2>/dev/null; do sudo -n -v; sleep 50; done >/dev/null 2>&1 3>&- &
  KEEPER=$!
}

duration() {
  if [ "$1" -ge 60 ]; then printf '%dm %ds' $(($1 / 60)) $(($1 % 60)); elif [ "$1" -gt 0 ]; then printf '%ds' "$1"; fi
}

# The running command's last lines, without colors, progress bars' redraws or anything that isn't plain text.
recent() {
  tail -c 4000 "$LOG" | LC_ALL=C tr '\r' '\n' | LC_ALL=C sed $'s/\033\\[[0-9;?]*[a-zA-Z]//g' |
    LC_ALL=C tr -cd '\40-\176\n' |
    awk -v count="$1" '/^== / { n = 0; next } /[[:alnum:]]/ { last[n++] = $0 }
      END { for (i = (n > count ? n - count : 0); i < n; i++) print last[i] }'
}

spin() {
  local frames=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏) i=0 width room time detail=""
  width="$(stty size 2>/dev/null </dev/tty | cut -d' ' -f2 || true)"
  if [ -z "$width" ] || [ "$width" -eq 0 ]; then width=80; fi
  while kill -0 $$ 2>/dev/null; do
    time="$(duration $((SECONDS - BEGAN)))"
    room=$((width - ${#ACTIVE} - ${#time} - 9))
    if [ $((i % 5)) -eq 0 ] && [ "$room" -gt 12 ]; then detail="$(recent 1 | cut -c "1-$room")"; fi
    printf '\r  %s%s%s %s  %s%s  %s%s\033[K' "$BLUE" "${frames[$((i % 10))]}" "$PLAIN" "$ACTIVE" "$DIM" "$time" "$detail" "$PLAIN" >&3
    i=$((i + 1))
    sleep 0.1
  done
}

begin() {
  ACTIVE="$1" BEGAN=$SECONDS
  printf '\n== %s\n' "$1" >>"$LOG"
  if [ -n "$ANIMATED" ]; then
    printf '\033[?25l' >&3
    spin 2>/dev/null &
    SPINNER=$!
  fi
}

settle() {
  if [ -n "$SPINNER" ]; then
    kill "$SPINNER" 2>/dev/null || true
    wait "$SPINNER" 2>/dev/null || true
    SPINNER=""
    printf '%s\033[?25h' "$CLEAR" >&3
  fi
}

# Runs a command behind the spinner. If it fails the script ends, showing the end of its output.
run() {
  begin "$1"
  shift
  "$@" </dev/null >>"$LOG" 2>&1
  settle
  ok "$ACTIVE" "$(duration $((SECONDS - BEGAN)))"
  ACTIVE=""
}

# The same for a command the script can do without: returns its failure. Give it one command, not a
# function of several, since bash then carries on past a failure inside it.
attempt() {
  local status=0
  begin "$1"
  shift
  "$@" </dev/null >>"$LOG" 2>&1 || status=$?
  settle
  if [ "$status" -eq 0 ]; then
    ok "$ACTIVE" "$(duration $((SECONDS - BEGAN)))"
  else
    FAILED=1
    line "  ${YELLOW}✗$PLAIN $ACTIVE"
  fi
  ACTIVE=""
  return "$status"
}

# The closing list. A script run by another hands its list over instead.
left_for_you() {
  if [ "${#TODO[@]}" -eq 0 ]; then return; fi
  if [ -n "${SETUP_TODO:-}" ]; then
    printf '%s\n' "${TODO[@]}" >>"$SETUP_TODO"
    return
  fi
  line
  line "  ${BOLD}Left for you$PLAIN"
  local item number=0
  while read -r item; do
    number=$((number + 1))
    line "  $YELLOW$number$PLAIN ${item%%: *}"
    case "$item" in *": "*) line "    $BLUE${item#*: }$PLAIN" ;; esac
  done < <(printf '%s\n' "${TODO[@]}" | awk '!seen[$0]++')
}

leave() {
  local status=$? text
  trap - EXIT INT
  settle
  if [ -n "$KEEPER" ]; then kill "$KEEPER" 2>/dev/null || true; fi
  if [ "$status" -eq 130 ]; then
    line
    line "  ${YELLOW}Cancelled.$PLAIN Run it again to carry on: it skips what's done."
    line
  elif [ "$status" -ne 0 ] && [ -z "$STOPPED" ]; then
    FAILED=1
    line "  ${RED}✗$PLAIN ${ACTIVE:-Stopped by an error}"
    if [ -n "$ACTIVE" ]; then
      recent 15 | while read -r text; do line "    ${DIM}│ $text$PLAIN"; done
    fi
    line
    line "  Once that's fixed, run it again: it skips what's done."
  fi
  if [ -n "$FAILED" ]; then line "  ${DIM}Full log: $LOG$PLAIN"; else rm -f "$LOG"; fi
  exit "$status"
}
trap leave EXIT
trap 'exit 130' INT
