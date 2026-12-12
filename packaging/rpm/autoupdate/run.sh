#!/usr/bin/env bash
# t3code-autoupdate.service: sync the fork, build HEAD's RPM, and install it unless T3 Code is open.
# Runs in its own clone because sync.sh switches branches and rebases.
set -euo pipefail

main() {
  cd "$(git -C "$(dirname "${BASH_SOURCE[0]}")" rev-parse --show-toplevel)"

  # A run interrupted mid-rebase leaves it open, and sync.sh refuses to start.
  if git rev-parse -q --verify REBASE_HEAD >/dev/null; then git rebase --abort; fi

  .agents/skills/fork-sync/scripts/sync.sh ||
    fail "fork sync failed (likely an upstream conflict). Run fork-sync in your own checkout."
  packaging/rpm/build.sh || fail "RPM build failed."

  # Echoed from this process so it lands in the user unit's journal, not under root's uid.
  local rc=0 out
  out=$(sudo -n /usr/local/sbin/t3code-install-local 2>&1) || rc=$?
  echo "$out"
  case $rc in
    0) ;;
    75) notify normal "T3 Code update ready" "Quit T3 Code and run: systemctl --user start t3code-autoupdate. Or reboot." ;;
    *) fail "install failed (exit $rc)." ;;
  esac
}

notify() { notify-send -u "$1" -a "T3 Code update" "$2" "$3" 2>/dev/null || true; }
fail() {
  echo "autoupdate: $1" >&2
  notify critical "T3 Code update failed" "$1 Logs: journalctl --user -u t3code-autoupdate"
  exit 1
}

main "$@"
