#!/usr/bin/env bash

# TPM plugin entry point.
# TPM executes every *.tmux file in the plugin directory.

CURRENT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Keep reusable Bash functions outside the entry point. As the plugin grows,
# add more files under lib/ and source them here.
source "${CURRENT_DIR}/lib/misc.sh"

main() {
  misc_init_options
  misc_configure_zv_copy_line
  misc_configure_synchronize_panes
  misc_configure_paste_buffer_to_session_panes
}

main "$@"

# vim: ft=sh
# Local Variables:
# mode: sh
# End:
