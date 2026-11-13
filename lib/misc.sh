#!/usr/bin/env bash

# Set a user option only when it has not been configured by the user.
# This gives the plugin useful defaults without overwriting tmux.conf.
misc_set_default() {
	local option="$1"
	local value="$2"

	if ! tmux show-option -gqv "$option" >/dev/null 2>&1; then
		tmux set-option -gq "$option" "$value"
	fi
}

misc_init_options() {
	# User-customizable plugin options. Put overrides before the TPM line in
	# tmux.conf, for example:
	#   set -g @misc-zv-copy-line-key C-y
	#   set -g @misc-zv-copy-line-delay 0.4
	misc_set_default @misc-zv-copy-line-key C-y
	misc_set_default @misc-zv-copy-line-delay 0.4
	misc_set_default @misc-paste-buffer-log on

	misc_set_default status-keys vi
	misc_set_default mode-keys vi
}

misc_configure_zv_copy_line() {
	local key
	local delay

	key="$(tmux show-option -gv @misc-zv-copy-line-key)"
	delay="$(tmux show-option -gv @misc-zv-copy-line-delay)"

	# 目前延迟0.4s,有些慢的机器可能复制失败, mode-vi下会拷贝换行， cursor-left 在最后一个字符停止
	# 暂时不复制到系统粘贴版，直接  C-b p, 从tmux buffer 中复制
	# tmux3.8 remove send-keys -X cursor-left; 不会再自动带换行

	# Keep the alias so the action can also be invoked with:
	#   tmux zv-copy-line
	tmux set-option -s command-alias[zv-copy-line] \
		"zv-copy-line=run-shell -C \"send-keys C-a; run-shell -d ${delay}; copy-mode; send-keys -X copy-end-of-line-and-cancel; send-keys C-e\""

	tmux bind-key -T prefix "$key" run-shell -C zv-copy-line
}

misc_configure_synchronize_panes() {
	tmux bind-key S setw synchronize-panes \; \
		display 'sync #{?synchronize-panes,on,off}'
}

misc_configure_paste_buffer_to_session_panes() {
	tmux bind-key M-s run-shell \
		"${CURRENT_DIR}/scripts/paste-buffer-to-session-panes.sh"
}

# Add more plugin features as focused functions, then call them from main in
# misc.tmux. Runtime commands that need a separate process can live under
# scripts/ and be registered with tmux run-shell from here.

# vim: ft=sh
