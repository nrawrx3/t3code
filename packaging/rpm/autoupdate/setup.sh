#!/usr/bin/env bash
# Set up the daily fork sync + local install, or undo it. Idempotent; asks for sudo once.
#   packaging/rpm/autoupdate/setup.sh           install or refresh
#   packaging/rpm/autoupdate/setup.sh --remove  undo everything except the clone and the RPM repo
set -euo pipefail

die() { echo "autoupdate-setup: $*" >&2; exit 1; }

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
clone=$HOME/werk/t3code-autosync
repo_dir=${T3CODE_RPM_REPO:-$HOME/werk/t3code-rpms}
user_units=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user
root_script=/usr/local/sbin/t3code-install-local
sudoers=/etc/sudoers.d/t3code-autoupdate
boot_unit=/etc/systemd/system/t3code-install-local.service

if [ "${1:-}" = --remove ]; then
  systemctl --user disable --now t3code-autoupdate.timer 2>/dev/null || true
  rm -f "$user_units"/t3code-autoupdate.{service,timer}
  systemctl --user daemon-reload
  sudo systemctl disable t3code-install-local.service 2>/dev/null || true
  sudo rm -f "$boot_unit" "$sudoers" "$root_script"
  sudo systemctl daemon-reload
  echo "autoupdate-setup: removed. Kept $clone, $repo_dir and /etc/yum.repos.d/t3code-local.repo"
  exit 0
fi

[ -f "$repo_dir/t3code-local.repo" ] || die "no $repo_dir yet; run packaging/rpm/build.sh once first"

if [ ! -d "$clone/.git" ]; then
  git clone "$(git -C "$here" remote get-url origin)" "$clone"
fi
[ -x "$clone/packaging/rpm/autoupdate/run.sh" ] ||
  die "$clone has no packaging/rpm/autoupdate/run.sh; push this commit to origin, then: git -C $clone pull"

sudo install -m0755 -o root -g root "$here/t3code-install-local" "$root_script"
rule=$(mktemp)
trap 'rm -f "$rule"' EXIT
# The trailing "" forbids arguments.
printf '%s ALL=(root) NOPASSWD: %s ""\n' "$USER" "$root_script" >"$rule"
sudo visudo -cqf "$rule" || die "generated sudoers rule failed visudo"
sudo install -m0440 -o root -g root "$rule" "$sudoers"
sudo install -m0644 -o root -g root "$repo_dir/t3code-local.repo" /etc/yum.repos.d/t3code-local.repo
sudo install -m0644 -o root -g root "$here/t3code-install-local.service" "$boot_unit"
sudo systemctl daemon-reload
sudo systemctl enable t3code-install-local.service

mkdir -p "$user_units"
install -m0644 "$here"/t3code-autoupdate.{service,timer} "$user_units/"
systemctl --user daemon-reload
systemctl --user enable --now t3code-autoupdate.timer

echo "autoupdate-setup: done. Next run: $(systemctl --user show -P NextElapseUSecRealtime t3code-autoupdate.timer)"
echo "autoupdate-setup: run now with: systemctl --user start t3code-autoupdate"
