#!/bin/bash

if [ `id -u` != "0" ]; then
	echo "EXIT[ERR]: need to run as root, exiting"
	exit -1
fi

source ./common_bash_funcs.sh

# GitHub CLI (gh) from GitHub's official apt repo; Ubuntu's own gh package lags
# far behind. Not a snap.
KEYRING=/etc/apt/keyrings/githubcli-archive-keyring.gpg
REPO_FILE=/etc/apt/sources.list.d/github-cli.list

mkdir -p -m 755 /etc/apt/keyrings
if curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o "$KEYRING"; then
	chmod 644 "$KEYRING"
	echo "deb [arch=$(dpkg --print-architecture) signed-by=$KEYRING] https://cli.github.com/packages stable main" > "$REPO_FILE"
	apt_update
	apt_install_auto_yes gh
else
	func_print_fail_message "GitHub CLI keyring download failed"
fi

func_print_info_message "script end `basename "$0"`"
exit 0
