#!/bin/bash

if [ "$(id -u)" != "0" ]; then
	echo "EXIT[ERR]: need to run as root, exiting"
	exit 1
fi

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/common_bash_funcs.sh"

# This vendor-maintained redirect is preferable to pinning an mLink version.
MLINK_LATEST_URL="https://s.mblock.cc/download/mlink-deb"

install_latest_mlink() {
	local arch
	local package
	local package_arch
	local package_name
	arch=$(dpkg --print-architecture)

	if [ "$arch" != "amd64" ]; then
		func_print_warn_message "mLink skipped: Makeblock only publishes an amd64 Linux package (detected $arch)"
		return 0
	fi

	package=$(mktemp --suffix=.deb)
	if [ -z "$package" ]; then
		func_print_fail_message "mLink installation failed: could not create a temporary file; continuing"
		return 0
	fi

	func_print_info_message "Downloading the latest official mLink package"
	if ! curl --fail --location --silent --show-error \
		--retry 3 --retry-all-errors --connect-timeout 15 \
		"$MLINK_LATEST_URL" -o "$package"; then
		func_print_fail_message "mLink download failed; Makeblock's latest-package redirect may be unavailable"
		rm -f "$package"
		return 0
	fi

	if ! dpkg-deb --info "$package" >/dev/null 2>&1; then
		func_print_fail_message "mLink download is not a valid Debian package; continuing"
		rm -f "$package"
		return 0
	fi

	package_arch=$(dpkg-deb --field "$package" Architecture 2>/dev/null)
	package_name=$(dpkg-deb --field "$package" Package 2>/dev/null)
	if [ "$package_arch" != "$arch" ] || [[ "${package_name,,}" != *mlink* ]]; then
		func_print_fail_message "mLink package validation failed (package=$package_name, architecture=$package_arch); continuing"
		rm -f "$package"
		return 0
	fi

	if DEBIAN_FRONTEND=noninteractive apt-get install -y "$package" >>install.log 2>&1; then
		func_print_ok_message "latest mLink package installed"
	else
		func_print_fail_message "mLink package installation failed; continuing"
	fi

	rm -f "$package"
	return 0
}

install_latest_mlink

func_print_info_message "script end $(basename "$0")"
exit 0
