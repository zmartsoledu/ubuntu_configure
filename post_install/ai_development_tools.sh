#!/bin/bash

if [ "$(id -u)" != "0" ]; then
	echo "EXIT[ERR]: need to run as root, exiting"
	exit 1
fi

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/common_bash_funcs.sh"

# AI development tools are deliberately best-effort. Each installer logs its
# own failure and returns success so that one unavailable vendor cannot prevent
# the remaining tools from being installed.
TARGET_USER="${SUDO_USER:-}"
if [ -z "$TARGET_USER" ] || [ "$TARGET_USER" = "root" ]; then
	TARGET_USER=$(awk -F: '$3 >= 1000 && $3 < 65534 { print $1; exit }' /etc/passwd)
fi

install_npm_cli() {
	local name="$1"
	local package="$2"
	local command_name="$3"

	if ! command -v npm >/dev/null 2>&1; then
		func_print_warn_message "$name CLI skipped: npm is not installed"
		return 0
	fi

	func_print_info_message "Installing/updating $name CLI"
	if npm install --global "$package" >>install.log 2>&1 && command -v "$command_name" >/dev/null 2>&1; then
		func_print_ok_message "$name CLI installed"
	else
		func_print_fail_message "$name CLI installation failed; continuing"
	fi
	return 0
}

install_copilot_cli() {
	local installer
	installer=$(mktemp)
	func_print_info_message "Installing/updating GitHub Copilot CLI"
	if curl -fsSL https://gh.io/copilot-install -o "$installer" \
		&& PREFIX=/usr/local bash "$installer" >>install.log 2>&1 \
		&& command -v copilot >/dev/null 2>&1; then
		func_print_ok_message "GitHub Copilot CLI installed"
	else
		func_print_fail_message "GitHub Copilot CLI installation failed; continuing"
	fi
	rm -f "$installer"
	return 0
}

install_claude_cli() {
	local installer
	installer=$(mktemp)

	if [ -z "$TARGET_USER" ]; then
		func_print_warn_message "Claude Code CLI skipped: could not identify the desktop user"
		return 0
	fi

	func_print_info_message "Installing/updating Claude Code CLI for $TARGET_USER"
	if curl -fsSL https://claude.ai/install.sh -o "$installer" \
		&& chmod 755 "$installer" \
		&& sudo -H -u "$TARGET_USER" bash "$installer" >>install.log 2>&1; then
		func_print_ok_message "Claude Code CLI installed for $TARGET_USER"
	else
		func_print_fail_message "Claude Code CLI installation failed; continuing"
	fi
	rm -f "$installer"
	return 0
}

install_cursor() {
	local keyring=/etc/apt/keyrings/cursor.gpg
	local repo_file=/etc/apt/sources.list.d/cursor.list
	local arch
	arch=$(dpkg --print-architecture)

	case "$arch" in
		amd64|arm64) ;;
		*)
			func_print_warn_message "Cursor skipped: unsupported architecture $arch"
			return 0
			;;
	esac

	func_print_info_message "Configuring the official Cursor apt repository"
	mkdir -p /etc/apt/keyrings
	if curl -fsSL https://downloads.cursor.com/keys/anysphere.asc \
		| gpg --dearmor --yes -o "$keyring" >>install.log 2>&1; then
		chmod 644 "$keyring"
		echo "deb [arch=amd64,arm64 signed-by=$keyring] https://downloads.cursor.com/aptrepo stable main" > "$repo_file"
		if apt-get update >>install.log 2>&1 \
			&& DEBIAN_FRONTEND=noninteractive apt-get install -y cursor >>install.log 2>&1; then
			func_print_ok_message "Cursor IDE installed"
		else
			func_print_fail_message "Cursor IDE installation failed; continuing"
		fi
	else
		func_print_fail_message "Cursor repository key setup failed; continuing"
	fi
	return 0
}

install_chatgpt_desktop() {
	local arch
	local package_arch
	local package
	local url
	arch=$(dpkg --print-architecture)

	case "$arch" in
		amd64) package_arch=amd64 ;;
		arm64) package_arch=arm64 ;;
		*)
			func_print_warn_message "ChatGPT/Codex desktop skipped: unsupported architecture $arch"
			return 0
			;;
	esac

	package=$(mktemp --suffix=.deb)
	url="https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_${package_arch}.deb"
	func_print_info_message "Installing ChatGPT desktop with Codex"
	if curl -fsSL "$url" -o "$package" \
		&& DEBIAN_FRONTEND=noninteractive apt-get install -y "$package" >>install.log 2>&1; then
		func_print_ok_message "ChatGPT desktop with Codex installed"
	else
		func_print_fail_message "ChatGPT/Codex desktop installation failed; continuing"
	fi
	rm -f "$package"
	return 0
}

install_claude_desktop() {
	local keyring=/usr/share/keyrings/claude-desktop-archive-keyring.asc
	local repo_file=/etc/apt/sources.list.d/claude-desktop.list

	func_print_info_message "Configuring the official Claude Desktop apt repository"
	if curl -fsSLo "$keyring" https://downloads.claude.ai/claude-desktop/key.asc; then
		chmod 644 "$keyring"
		echo "deb [signed-by=$keyring] https://downloads.claude.ai/claude-desktop/apt/stable stable main" > "$repo_file"
		if apt-get update >>install.log 2>&1 \
			&& DEBIAN_FRONTEND=noninteractive apt-get install -y claude-desktop >>install.log 2>&1; then
			func_print_ok_message "Claude Desktop installed"
		else
			func_print_fail_message "Claude Desktop installation failed; continuing"
		fi
	else
		func_print_fail_message "Claude Desktop repository key setup failed; continuing"
	fi
	return 0
}

# Start a desktop app at every user's login via /etc/xdg/autostart. A user can
# override or disable it with a same-named file in ~/.config/autostart.
add_login_autostart() {
	local file="/etc/xdg/autostart/$1.desktop"
	local name=$2
	local exec_cmd=$3
	local delay=$4

	if ! command -v "$exec_cmd" >/dev/null 2>&1; then
		func_print_warn_message "$name autostart skipped: $exec_cmd not installed"
		return 0
	fi
	cat > "$file" <<EOF
[Desktop Entry]
Type=Application
Name=$name
Comment=Start $name at login
Exec=$exec_cmd
Icon=$exec_cmd
TryExec=$exec_cmd
Terminal=false
X-GNOME-Autostart-enabled=true
X-GNOME-Autostart-Delay=$delay
EOF
	chmod 644 "$file"
	func_print_ok_message "$name starts at login"
	return 0
}

install_npm_cli "Codex" "@openai/codex@latest" codex
install_copilot_cli
install_claude_cli
install_cursor
install_chatgpt_desktop
install_claude_desktop
add_login_autostart com.anthropic.Claude "Claude" claude-desktop 10
add_login_autostart chatgpt "ChatGPT" chatgpt 15

func_print_info_message "script end $(basename "$0")"
exit 0
