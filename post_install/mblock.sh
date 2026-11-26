#!/bin/bash

if [ "$(id -u)" != "0" ]; then
	echo "EXIT[ERR]: need to run as root, exiting"
	exit 1
fi

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/common_bash_funcs.sh"

install_mblock_launcher() {
	func_print_info_message "Installing mBlock 5 web launcher"

	if ! cat > /usr/local/bin/mblock5 <<'EOF'
#!/bin/bash
MBLOCK_URL="https://ide.mblock.cc/"

for browser in google-chrome-stable google-chrome microsoft-edge-stable chromium chromium-browser; do
	if command -v "$browser" >/dev/null 2>&1; then
		exec "$browser" --app="$MBLOCK_URL"
	fi
done

if command -v xdg-open >/dev/null 2>&1; then
	exec xdg-open "$MBLOCK_URL"
fi

echo "Unable to open $MBLOCK_URL: install a supported browser or xdg-utils." >&2
exit 1
EOF
	then
		func_print_fail_message "could not create the mBlock 5 launcher; continuing"
		return 0
	fi

	chmod 755 /usr/local/bin/mblock5
	if cat > /usr/share/applications/mblock5.desktop <<EOF
[Desktop Entry]
Name=mBlock 5
Comment=Makeblock block-based and Python coding environment
Exec=/usr/local/bin/mblock5
Icon=applications-development
Terminal=false
Type=Application
Categories=Development;Education;
StartupNotify=true
EOF
	then
		chmod 644 /usr/share/applications/mblock5.desktop
		func_print_ok_message "mBlock 5 web launcher installed"
	else
		func_print_fail_message "could not create the mBlock 5 desktop entry; continuing"
	fi
	return 0
}

"$SCRIPT_DIR/mlink.sh" || func_print_warn_message "mLink installation failed unexpectedly; continuing"
install_mblock_launcher

func_print_info_message "script end $(basename "$0")"
exit 0
