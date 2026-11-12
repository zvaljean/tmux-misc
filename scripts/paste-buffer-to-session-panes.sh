#!/usr/bin/env bash

set -u

buffer_content="$(tmux save-buffer - 2>/dev/null)" || {
  tmux display-message 'paste-to-session: cannot read tmux buffer'
  exit 1
}

# Refuse to broadcast commands that can cause destructive or wide-impact
# changes. The check is deliberately conservative: one match aborts the
# whole operation before anything is sent to a pane.
dangerous_command_regex='(^|[;&|[:space:](/])((sudo|doas)[[:space:]]+)?(rm|rmdir|mkfs|fdisk|parted|wipefs|shred|shutdown|reboot|poweroff|halt)([[:space:]]|$)|(^|[;&|[:space:](/])dd[[:space:]]+.*(if=|of=)|(^|[;&|[:space:](/])git[[:space:]]+reset[[:space:]]+.*--hard([[:space:]]|$)|(^|[;&|[:space:](/])git[[:space:]]+clean[[:space:]]+.*-[a-zA-Z]*f|(^|[;&|[:space:](/])docker[[:space:]]+system[[:space:]]+prune([[:space:]]|$)|(^|[;&|[:space:](/])kubectl[[:space:]]+delete([[:space:]]|$)'

if [[ "$buffer_content" =~ $dangerous_command_regex ]]; then
  tmux display-message \
    'paste-to-session: blocked; dangerous command detected in buffer'
  exit 1
fi

session_id="$(tmux display-message -p '#{session_id}')" || exit 1

shell_command_regex='^(bash|zsh|fish|sh|dash|ksh|mksh|tmux)$'
non_shell_panes="$(
  tmux list-panes -s -t "$session_id" \
    -F '#{pane_id}\t#{pane_current_command}' |
    while IFS=$'\t' read -r pane_id current_command; do
      if [[ ! "$current_command" =~ $shell_command_regex ]]; then
        printf '%s (%s)\n' "$pane_id" "$current_command"
      fi
    done
)"

if [[ -n "$non_shell_panes" ]]; then
  tmux display-message \
    "paste-to-session: blocked; non-shell pane: ${non_shell_panes//$'\n'/, }"
  exit 1
fi

tmux list-panes -s -t "$session_id" -F '#{pane_id}' |
  while IFS= read -r pane_id; do
    tmux paste-buffer -p -t "$pane_id" \; \
      send-keys -t "$pane_id" Enter
  done
