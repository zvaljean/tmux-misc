#!/usr/bin/env bash

set -u

session_id=''
buffer_content=''
non_shell_panes=''

# Refuse to broadcast commands that can cause destructive or wide-impact
# changes. The check is deliberately conservative.
dangerous_command_regex='(^|[;&|[:space:](/])((sudo|doas)[[:space:]]+)?(rm|rmdir|mkfs|fdisk|parted|wipefs|shred|shutdown|reboot|poweroff|halt)([[:space:]]|$)|(^|[;&|[:space:](/])dd[[:space:]]+.*(if=|of=)|(^|[;&|[:space:](/])git[[:space:]]+reset[[:space:]]+.*--hard([[:space:]]|$)|(^|[;&|[:space:](/])git[[:space:]]+clean[[:space:]]+.*-[a-zA-Z]*f|(^|[;&|[:space:](/])docker[[:space:]]+system[[:space:]]+prune([[:space:]]|$)|(^|[;&|[:space:](/])kubectl[[:space:]]+delete([[:space:]]|$)'

shell_command_regex='^(bash|zsh|fish|sh|dash|ksh|mksh|tmux)$'

logging_enabled() {
	local value

	value="$(tmux show-option -gqv @misc-paste-buffer-log 2>/dev/null || true)"
	[[ -z "$value" || "$value" == on || "$value" == true || "$value" == 1 ]]
}

write_block_log() {
	local reason="$1"
	local details="${2:-}"
	local log_dir
	local log_file

	logging_enabled || return 1

	umask 077
	log_dir="$(mktemp -d "${TMPDIR:-/tmp}/tmux-misc-blocked.XXXXXX")" || return 1
	log_file="${log_dir}/blocked.log"

	{
		printf 'time=%s\n' "$(date '+%Y-%m-%dT%H:%M:%S%z')"
		printf 'reason=%s\n' "$reason"
		printf 'session_id=%s\n' "$session_id"
		if [[ -n "$details" ]]; then
			printf '\n[details]\n%s\n' "$details"
		fi
		printf '\n[buffer]\n%s\n' "$buffer_content"
		printf '\n[non-shell-panes]\n%s\n' "$non_shell_panes"
	} >"$log_file" || return 1

	tmux display-message "paste-to-session: blocked; log: $log_file"
	return 0
}

report_block() {
	local reason="$1"
	local details="${2:-}"

	if ! write_block_log "$reason" "$details"; then
		if [[ -n "$details" ]]; then
			tmux display-message "paste-to-session: blocked; $reason: $details"
		else
			tmux display-message "paste-to-session: blocked; $reason"
		fi
	fi
}

check_session() {
	local result

	if ! result="$(tmux display-message -p '#{session_id}' 2>&1)"; then
		report_block 'failed to determine current session' "$result"
		return 1
	fi

	session_id="$result"
}

check_buffer_content() {
	local result

	if ! result="$(tmux save-buffer - 2>&1)"; then
		buffer_content=''
		report_block 'failed to read tmux buffer' "$result"
		return 1
	fi

	buffer_content="$result"

	if [[ "$buffer_content" =~ $dangerous_command_regex ]]; then
		report_block 'dangerous command detected in buffer'
		return 1
	fi
}

check_panes() {
	local pane_list

	# tmux keeps \t literal in -F output, so use an explicit delimiter here.
	if ! pane_list="$(tmux list-panes -s -t "$session_id" -F '#{pane_id}|#{pane_current_command}' 2>&1)"; then
		non_shell_panes=''
		report_block 'failed to list panes' "$pane_list"
		return 1
	fi

	non_shell_panes="$(
		while IFS='|' read -r pane_id current_command; do
			if [[ ! "$current_command" =~ $shell_command_regex ]]; then
				printf '%s (%s)\n' "$pane_id" "$current_command"
			fi
		done <<< "$pane_list"
	)"

	if [[ -n "$non_shell_panes" ]]; then
		report_block "non-shell pane: ${non_shell_panes//$'\n'/, }"
		return 1
	fi
}

paste_buffer_to_panes() {
	local pane_id

	while IFS= read -r pane_id; do
		tmux paste-buffer -p -t "$pane_id" \; \
			send-keys -t "$pane_id" Enter
	done < <(tmux list-panes -s -t "$session_id" -F '#{pane_id}')
}

main() {
	check_session || return 1
	check_buffer_content || return 1
	check_panes || return 1
	paste_buffer_to_panes
}

main "$@"
