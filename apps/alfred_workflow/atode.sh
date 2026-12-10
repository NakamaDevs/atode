#!/bin/sh
# The one script of the Atode Alfred workflow (#28). Each object of the
# workflow runs it with an action:
#
#   ./atode.sh search <words>   Script Filter JSON for the search keyword
#   ./atode.sh act <url>        what Enter does on a result; the variable
#                               "action" of the item says what: open, read,
#                               archive, or login
#   ./atode.sh save [url]       save the URL, or the frontmost browser tab
#   ./atode.sh login            ask for a token and give it to the CLI
#   ./atode.sh logout           delete the token
#
# All logic is in the atode CLI. This script finds the CLI, calls it with
# the profile of the workflow, and prints the text of the notification.
#
# The token is never an argument, a variable of the workflow, or output:
# the dialog gives it to this script, and this script gives it to the CLI
# on standard input. The CLI stores it in the Keychain.
#
# Variables of the workflow configuration: atode_path, server_url.
# atode_profile replaces the profile "alfred" in a test.
set -u

profile=${atode_profile:-alfred}
server=${server_url:-https://atode.nakamadevs.com/}
here=$(cd "$(dirname "$0")" && pwd)
command=${1:-}
arg=${2:-}

# Sets "cli" to the atode CLI. Fails when there is none.
find_cli() {
  cli=${atode_path:-}
  case $cli in
    \~/*) cli=$HOME/${cli#\~/} ;;
  esac
  if [ -z "$cli" ]; then
    for candidate in "$HOME/.local/bin/atode" /opt/homebrew/bin/atode /usr/local/bin/atode; do
      if [ -x "$candidate" ]; then
        cli=$candidate
        break
      fi
    done
  fi
  [ -n "$cli" ] && [ -f "$cli" ] && [ -x "$cli" ]
}

atode() {
  "$cli" --profile "$profile" "$@"
}

# One Script Filter item that Enter does not use. The texts are fixed, and
# they hold no character that JSON must escape.
item() {
  printf '{"items":[{"title":"%s","subtitle":"%s","valid":false}]}\n' "$1" "$2"
}

# Starts a sync that this script does not wait for. It calls the CLI and
# not the function "atode": dash does not apply the redirections to a
# function that runs in the background, and Alfred would wait for it.
sync_later() {
  ("$cli" --profile "$profile" "$@" >/dev/null 2>&1 </dev/null &)
}

no_cli='Atode did not find the atode CLI. Set its path in the configuration of the workflow.'

case $command in
  search)
    if ! find_cli; then
      item 'Install the atode CLI' 'Then set its path in the configuration of this workflow.'
      exit 0
    fi
    if out=$(atode alfred search -- "$arg" 2>/dev/null) && [ -n "$out" ]; then
      printf '%s\n' "$out"
    elif atode alfred sync >/dev/null 2>&1; then
      # The CLI has the commands of the workflow, so the cause is another.
      item 'Atode failed' 'Run atode sync --profile alfred in a terminal to see why.'
      exit 0
    else
      item 'Update the atode CLI' 'This workflow needs atode 0.4.0 or later.'
      exit 0
    fi
    # The CLI syncs only when the last sync is more than 10 minutes old.
    sync_later alfred sync
    ;;
  act)
    if ! find_cli; then
      printf '%s\n' "$no_cli"
      exit 0
    fi
    case ${action:-open} in
      open)
        # No text: a notification for each opened link is noise.
        if ! out=$(atode open -- "$arg" 2>&1 >/dev/null); then
          printf '%s\n' "$out"
        fi
        ;;
      read)
        if out=$(atode read -- "$arg" 2>&1); then
          echo 'Marked as read'
        else
          printf '%s\n' "$out"
        fi
        ;;
      archive)
        if out=$(atode archive -- "$arg" 2>&1); then
          echo 'Archived'
        else
          printf '%s\n' "$out"
        fi
        ;;
      login) exec "$0" login ;;
      *) echo 'Atode does not know that action.' ;;
    esac
    ;;
  save)
    if ! find_cli; then
      printf '%s\n' "$no_cli"
      exit 0
    fi
    tab='{}'
    if [ -z "$arg" ]; then
      tab=$(osascript -l JavaScript "$here/front_tab.js" 2>/dev/null) || tab='{}'
    fi
    if ! out=$(atode alfred save --front-tab "$tab" -- "$arg" 2>&1); then
      case $out in
        *'not a command'*) out='Update the atode CLI: this workflow needs atode 0.4.0 or later.' ;;
      esac
    fi
    printf '%s\n' "$out"
    ;;
  login)
    if ! find_cli; then
      printf '%s\n' "$no_cli"
      exit 0
    fi
    # The server is an argument of the AppleScript, not a part of its text.
    if ! token=$(
      osascript - "$server" 2>/dev/null <<'APPLESCRIPT'
on run argv
  tell me to activate
  set question to "Make a client in the Atode web app at " & (item 1 of argv) & " and paste its token here."
  set answer to display dialog question default answer "" with title "Atode" buttons {"Cancel", "Sign in"} default button "Sign in" cancel button "Cancel" with hidden answer
  return text returned of answer
end run
APPLESCRIPT
    ); then
      echo 'Sign-in cancelled'
      exit 0
    fi
    if [ -z "$token" ]; then
      echo 'No token was pasted'
      exit 0
    fi
    # printf is a part of the shell, so the token is in no process list.
    if out=$(printf '%s\n' "$token" | atode login --token --server "$server" 2>&1); then
      echo 'Signed in to Atode'
      # The first sync fills the local copy. It is the plain sync, so it
      # does not hold back the sync of the first search.
      sync_later sync
    else
      # The CLI prints no token. This is a second guard.
      case $out in
        *"$token"*) out='The sign-in failed.' ;;
      esac
      printf '%s\n' "$out"
    fi
    ;;
  logout)
    if ! find_cli; then
      printf '%s\n' "$no_cli"
      exit 0
    fi
    if atode logout >/dev/null 2>&1; then
      echo 'Signed out of Atode. Revoke the client in the web app to end its token.'
    else
      echo 'Atode could not delete the token.'
    fi
    ;;
  *)
    echo 'atode.sh: the action is search, act, save, login, or logout.' >&2
    exit 1
    ;;
esac
