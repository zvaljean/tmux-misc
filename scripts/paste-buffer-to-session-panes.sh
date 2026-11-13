#!/usr/bin/env bash

set -u

buffer_content="$(tmux save-buffer - 2>/dev/null)" || {
  tmux display-message 'paste-to-session: cannot read tmux buffer'
  exit 1
}

session_id="$(tmux display-message -p '#{session_id}')" || exit 1

logging_enabled() {
  local value

  value="$(tmux show-option -gqv @misc-paste-buffer-log 2>/dev/null || true)"
  [[ -z "$value" || "$value" == on || "$value" == true || "$value" == 1 ]]
}

write_block_log() {
  local reason="$1"
  local log_dir
  local log_file

  logging_enabled || return 0

  umask 077
  log_dir="$(mktemp -d "${TMPDIR:-/tmp}/tmux-misc-blocked.XXXXXX")" || return 0
  log_file="${log_dir}/blocked.log"

  {
    printf 'time=%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')"
    printf 'reason=%s\n' "$reason"
    printf 'session_id=%s\n' "$session_id"
    printf '\n[buffer]\n%s\n' "$buffer_content"
    printf '\n[non-shell-panes]\n%s\n' "${non_shell_panes:-}"
  } >"$log_file"

  tmux display-message "paste-to-session: blocked; log: ${log_file}"
}

# Refuse to broadcast commands that can cause destructive or wide-impact
# changes. The check is deliberately conservative: one match aborts the
# whole operation before anything is sent to a pane.
dangerous_command_regex='(^|[;&|[:space:](/])((sudo|doas)[[:space:]]+)?(rm|rmdir|mkfs|fdisk|parted|wipefs|shred|shutdown|reboot|poweroff|halt)([[:space:]]|$)|(^|[;&|[:space:](/])dd[[:space:]]+.*(if=|of=)|(^|[;&|[:space:](/])git[[:space:]]+reset[[:space:]]+.*--hard([[:space:]]|$)|(^|[;&|[:space:](/])git[[:space:]]+clean[[:space:]]+.*-[a-zA-Z]*f|(^|[;&|[:space:](/])docker[[:space:]]+system[[:space:]]+prune([[:space:]]|$)|(^|[;&|[:space:](/])kubectl[[:space:]]+delete([[:space:]]|$)'

if [[ "$buffer_content" =~ $dangerous_command_regex ]]; then
  if logging_enabled; then
    write_block_log 'dangerous command detected in buffer'
  else
    tmux display-message \
      'paste-to-session: blocked; dangerous command detected in buffer'
  fi
  exit 1
fi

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
  if logging_enabled; then
    write_block_log "non-shell pane: ${non_shell_panes//$'\n'/, }"
  else
    tmux display-message \
      "paste-to-session: blocked; non-shell pane: ${non_shell_panes//$'\n'/, }"
  fi
  exit 1
fi

tmux list-panes -s -t "$session_id" -F '#{pane_id}' |
  while IFS= read -r pane_id; do
    tmux paste-buffer -p -t "$pane_id" \; \
      send-keys -t "$pane_id" Enter
  done
