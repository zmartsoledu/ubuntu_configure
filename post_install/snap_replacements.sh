#!/bin/bash
#
# Installs apt / vendor-official replacements for apps Ubuntu ships as snaps,
# so the machine stays snap-free (see 1_c_snap_cleanup.sh).
#
# usage: sudo ./snap_replacements.sh [core|optional|all]   (default: all)
#   core     - called by 3_post_graph.sh
#   optional - called by 4_graph_optionals.sh
#   all      - both; use it to repair a machine whose snaps were removed
#

if [ `id -u` != "0" ]; then
	echo "EXIT[ERR]: need to run as root, exiting"
	exit -1
fi

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
cd "$SCRIPT_DIR"
source ./common_bash_funcs.sh

SELECTION="${1:-all}"
case "$SELECTION" in
	core|optional|all) ;;
	*)
		echo "usage: $0 [core|optional|all]"
		exit 1
		;;
esac

# --- core -------------------------------------------------------------------

# Firefox and Thunderbird: the Ubuntu debs are snap transitional packages, so
# take both from the Mozilla team PPA and pin it above the Ubuntu archive.
install_mozilla_apps() {
	func_print_info_message "Setting up Firefox and Thunderbird from the Mozilla team PPA..."
	add_ppa mozillateam/ppa
	cat > /etc/apt/preferences.d/mozilla-firefox << 'EOF'
Package: *
Pin: release o=LP-PPA-mozillateam
Pin-Priority: 1001

Package: firefox thunderbird
Pin: version *snap*
Pin-Priority: -1
EOF
	# keep the PPA builds through unattended upgrades
	echo 'Unattended-Upgrade::Allowed-Origins:: "LP-PPA-mozillateam:${distro_codename}";' \
		> /etc/apt/apt.conf.d/51unattended-upgrades-mozilla
	apt_update
	# --allow-downgrades replaces an installed 1:1snap1 transitional package
	apt_group_install_auto_yes "firefox thunderbird" "--allow-downgrades"

	# The PPA's AppArmor profile (usr.bin.firefox) only allows ~/.mozilla, but
	# Firefox 147+ keeps new profiles in ~/.config/mozilla. Without this the
	# profile lock is denied and Firefox reports it is "already running".
	cat > /etc/apparmor.d/local/usr.bin.firefox << 'EOF'
# Site-specific additions and overrides for usr.bin.firefox.
# Added by ubuntu_configure snap_replacements.sh: XDG profile location.
owner @{HOME}/.config/mozilla/ rw,
owner @{HOME}/.config/mozilla/** rw,
owner @{HOME}/.config/mozilla/**/*.{db,parentlock,sqlite}* k,
owner @{HOME}/.config/mozilla/**/extensions/** mixr,
EOF
	if [ -f /etc/apparmor.d/usr.bin.firefox ]; then
		apparmor_parser -r /etc/apparmor.d/usr.bin.firefox
		func_print_ok_fail_on_ret_code "$?" "apparmor: firefox allowed ~/.config/mozilla"
	fi
}

install_powershell() {
	if which pwsh >/dev/null 2>&1; then
		func_print_info_message "PowerShell already installed"
		return 0
	fi
	func_print_info_message "Installing PowerShell from Microsoft..."
	func_install_deb_from_url "packages-microsoft-prod" \
		"https://packages.microsoft.com/config/ubuntu/$(lsb_release -rs)/packages-microsoft-prod.deb"
	apt_update
	apt_install_auto_yes powershell
}

install_slack() {
	local url
	url=$(curl -fsSL 'https://slack.com/downloads/instructions/linux?ddl=1&build=deb' \
		| grep -o 'https://downloads.slack-edge.com/[^"]*amd64\.deb' | head -n1)
	if [ -n "$url" ]; then
		func_install_deb_from_url "Slack" "$url"
	else
		func_print_fail_message "Could not determine the Slack .deb download URL"
	fi
}

install_discord() {
	func_install_deb_from_url "Discord" "https://discord.com/api/download?platform=linux&format=deb"
}

install_telegram() {
	func_print_info_message "Installing Telegram via direct download"
	local tmpdir
	tmpdir=$(mktemp -d)
	if curl -fsSL "https://telegram.org/dl/desktop/linux" -o "$tmpdir/telegram.tar.xz"; then
		rm -rf /opt/Telegram
		mkdir -p /opt
		tar -xJf "$tmpdir/telegram.tar.xz" -C /opt
		chmod +x /opt/Telegram/Telegram
		ln -sf /opt/Telegram/Telegram /usr/local/bin/telegram-desktop
		cat > /usr/share/applications/telegram-desktop.desktop <<'EOF'
[Desktop Entry]
Name=Telegram Desktop
Comment=Official desktop client for Telegram
Exec=/opt/Telegram/Telegram -- %u
Icon=/opt/Telegram/telegram.png
Terminal=false
Type=Application
Categories=Network;InstantMessaging;
MimeType=x-scheme-handler/tg;
EOF
		chmod 644 /usr/share/applications/telegram-desktop.desktop
		func_print_ok_message "Telegram installed under /opt/Telegram"
	else
		func_print_fail_message "Failed to download Telegram"
	fi
	rm -rf "$tmpdir"
}

# --- optional ---------------------------------------------------------------

install_teams_for_linux() {
	local url
	url=$(curl -fsSL https://api.github.com/repos/IsmaelMartinez/teams-for-linux/releases/latest \
		| grep -o '"browser_download_url": *"[^"]*amd64\.deb"' | head -n1 | cut -d'"' -f4)
	if [ -n "$url" ]; then
		func_install_deb_from_url "teams-for-linux" "$url"
	else
		func_print_warn_message "Could not locate teams-for-linux release"
	fi
}

install_storage_explorer() {
	local tmpdir
	tmpdir=$(mktemp -d)
	local archive="$tmpdir/storage.tar.gz"
	if curl -fsSL https://go.microsoft.com/fwlink/?LinkId=722418 -o "$archive"; then
		local extract_dir="$tmpdir/extracted"
		mkdir -p "$extract_dir"
		tar -xzf "$archive" -C "$extract_dir"
		# the archive is usually flat; older ones wrapped it in one folder
		local payload
		payload=$(dirname "$(find "$extract_dir" -maxdepth 2 -type f -name StorageExplorer | head -n1)")
		if [ ! -f "$payload/StorageExplorer" ]; then
			func_print_warn_message "Azure Storage Explorer archive format unexpected"
		else
			rm -rf /opt/StorageExplorer
			mkdir -p /opt
			mv "$payload" /opt/StorageExplorer
			chmod +x /opt/StorageExplorer/StorageExplorer 2>/dev/null || true
			ln -sf /opt/StorageExplorer/StorageExplorer /usr/local/bin/storage-explorer
			local icon_path
			icon_path=$(find /opt/StorageExplorer -maxdepth 4 -type f -name '*.png' | head -n1)
			[ -z "$icon_path" ] && icon_path=/opt/StorageExplorer/StorageExplorer
			cat > /usr/share/applications/storage-explorer.desktop <<EOF
[Desktop Entry]
Name=Azure Storage Explorer
Comment=Microsoft Azure Storage Explorer
Exec=/usr/local/bin/storage-explorer
Icon=$icon_path
Terminal=false
Type=Application
Categories=Utility;
EOF
			chmod 644 /usr/share/applications/storage-explorer.desktop
			func_print_ok_message "Azure Storage Explorer installed under /opt/StorageExplorer"
		fi
	else
		func_print_warn_message "Azure Storage Explorer download failed"
	fi
	rm -rf "$tmpdir"
}

install_doctl() {
	local url
	url=$(curl -fsSL https://api.github.com/repos/digitalocean/doctl/releases/latest \
		| grep -o '"browser_download_url": *"[^"]*linux-amd64\.tar\.gz"' | head -n1 | cut -d'"' -f4)
	if [ -n "$url" ] && curl -fsSL "$url" | tar -xz -C /usr/local/bin doctl; then
		chmod 755 /usr/local/bin/doctl
		func_print_ok_message "doctl installed to /usr/local/bin"
	else
		func_print_fail_message "doctl installation failed"
	fi
}

# --- main -------------------------------------------------------------------

apt_update

if [ "$SELECTION" = "core" ] || [ "$SELECTION" = "all" ]; then
	apt_group_install_auto_yes "ffmpeg pdftk-java"
	install_mozilla_apps
	install_powershell
	install_slack
	install_discord
	install_telegram
fi

if [ "$SELECTION" = "optional" ] || [ "$SELECTION" = "all" ]; then
	# shotcut, cool-retro-term, magic-wormhole and speedtest-cli replace the snaps 1:1
	apt_group_install_auto_yes "shotcut cool-retro-term magic-wormhole speedtest-cli"
	install_teams_for_linux
	install_storage_explorer
	install_doctl
fi

# Snap-only, no apt/official deb: lxd, microk8s, multipass, canonical-livepatch.
# Use docker.sh / vagrant.sh / virtualbox.sh / libvirt_kvm.sh instead.

func_print_info_message "script end `basename "$0"`"
exit 0
