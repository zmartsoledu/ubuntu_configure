#!/bin/bash

COL_RED="\e[31m"
COL_GRN="\e[32m"
COL_YEL="\e[33m"
COL_BLU="\e[34m"
COL_MAG="\e[35m"
COL_DFL="\e[39m"

function func_print_ok_message() {
    echo -e "${COL_GRN}`date +"%D-%T"` ok  :${COL_DFL} ""$1" | tee -a install.log
}

function func_print_fail_message() {
    echo -e "${COL_RED}`date +"%D-%T"` fail:${COL_DFL} ""$1" | tee -a install.log
}

function func_print_warn_message() {
    echo -e "${COL_YEL}`date +"%D-%T"` warn:${COL_DFL} ""$1" | tee -a install.log
}

function func_print_info_message() {
    echo -e "${COL_BLU}`date +"%D-%T"` info:${COL_DFL} ""$1" | tee -a install.log
}

function func_print_dbg_message() {
    if [ ! -z "$BASH_GEN_DBG" ]; then
	echo -e "${COL_MAG}`date +"%D-%T"` warn:${COL_DFL} ""$1" | tee -a install.log
    fi
}

function func_print_ok_fail_on_ret_code() {
    local __ret_code="$1"
    local __msg="$2"

    if [ "$__ret_code" == "0" ]; then
        func_print_ok_message "$2"
    else
        func_print_fail_message "$2"
    fi
}

function func_print_ok_info_on_ret_code() {
    local __ret_code="$1"
    local __msg="$2"

    if [ "$__ret_code" == "0" ]; then
        func_print_ok_message "$2"
    else
        func_print_info_message "$2"
    fi
}

function func_install_latest_deb_from_github() {
	local __github_comp_name="$1"

	local __dl_url=$(curl -s https://api.github.com/repos/${__github_comp_name}/releases/latest | grep "browser_download_url.*deb" | cut -d : -f 2,3 | tr -d \" | xargs)
	if [ ! -z "${__dl_url}" ]; then
		echo -e "\n\nattempting to download and install: $__github_comp_name"
		wget "${__dl_url}"
		sudo dpkg -i *.deb

		sudo apt install -f -y
		func_print_ok_fail_on_ret_code "$?" "deb_install: $__github_comp_name"
		rm *.deb
	else
		func_print_fail_message "cannot extract dload url for $__github_comp_name"
	fi
}

function check_and_cleanup_ppas() {
    # Run apt update and detect broken PPAs, then remove their source files
    func_print_info_message "Checking PPAs for broken entries..."
    local tmpfile
    tmpfile=$(mktemp)
    sudo apt-get update 2>&1 | tee "$tmpfile" >/dev/null
    # Extract hosts from error lines (404, NO_PUBKEY, etc.)
    local broken_hosts
    broken_hosts=$(grep -E "does not have a Release|NO_PUBKEY|404" "$tmpfile" | grep -oP "https?://[^/\s]+" | awk -F/ '{print $3}' | sort -u || true)
    for h in $broken_hosts; do
        for f in /etc/apt/sources.list.d/*; do
            [ -f "$f" ] || continue
            if grep -q "$h" "$f" 2>/dev/null; then
                func_print_warn_message "Removing broken source $f referencing $h"
                rm -f "$f" 2>/dev/null || true
            fi
        done
    done
    rm -f "$tmpfile"
}

function add_ppa() {
  local __ppa_name=""

  for __ppa_name_to_check in "$@"; do
    grep -h "^deb.*$__ppa_name_to_check" /etc/apt/sources.list.d/* > /dev/null 2>&1
    if [ "$?" != "0" ]
    then
        local __is_ppa_valid=""
        check_if_ppa_is_valid "__is_ppa_valid" "$__ppa_name_to_check"
        if [ "$__is_ppa_valid" == "0" ]; then
            echo "Adding ppa:$__ppa_name_to_check"
            sudo add-apt-repository -y ppa:$__ppa_name_to_check
            func_print_ok_message "add_ppa: $__ppa_name_to_check"
            # Cleanup any broken PPAs after adding
            check_and_cleanup_ppas
        else
            func_print_fail_message "add_ppa: $__ppa_name_to_check"
        fi
    else
        func_print_info_message "repo already exists ppa:$__ppa_name_to_check"
    fi
  done
}

function check_all_ppa_validity() {
    local __invalid_ppa_list=()

    for __ppa_to_chk in `grep -RoPish "ppa.launchpad.net/[^/]+/[^/ ]+" /etc/apt | sort -u | uniq | cut -d"/" -f2-`; do
        check_if_ppa_is_valid "__is_ppa_valid" "$__ppa_to_chk"
        if [ "$__is_ppa_valid" == "0" ]; then
            func_print_ok_message "check_ppa: $__ppa_to_chk"
        else
            func_print_fail_message "check_ppa: $__ppa_to_chk"
            __invalid_ppa_list+=("$__ppa_to_chk")
        fi
    done
    eval "$1=(${__invalid_ppa_list[*]})"
}

function check_if_ppa_is_valid() {
    local __ppa_name="$2"
    local __ppa_prefix=$(echo $__ppa_name | cut -d"/" -f1)
    local __ppa_suffix=${__ppa_name##*/}

    curl -fsSL https://launchpad.net/~"$__ppa_prefix"/+archive/ubuntu/"$__ppa_suffix" &>/dev/stdout | grep "\"`lsb_release -sc`\"" -m1 >/dev/null 2>&1
    eval "$1=\"$?\""
}

function add_to_sources_list() {
    local __repo_base_link="$1"
    local __flavour="$2"
    local __version_name=`lsb_release -sc`
    local __repo_link="deb $__repo_base_link $__version_name $__flavour"

    grep -h "^$__repo_link" /etc/apt/sources.list > /dev/null 2>&1
    if [ "$?" != "0" ]
    then
        curl -fsSL "${__repo_base_link}/dists/${__version_name}/Release" >/dev/null 2>&1
        if [ "$?" == "0" ]; then 
            echo "Adding repo:$__repo_link"
            sudo add-apt-repository -y "$__repo_link"
            func_print_ok_message "repo add: $__repo_link"
        else
            func_print_fail_message "repo add: $__repo_link"
        fi      
    else
      func_print_info_message "repo already exists: $__repo_link"
    fi
}

function apt_add() {
    local __repo_base_link="$1"
    local __version_name
    __version_name=$(lsb_release -sc)
    local __arch
    __arch=$(dpkg --print-architecture)
    local host
    host=$(echo "$__repo_base_link" | awk -F/ '{print $3}')
    local keyring="/etc/apt/keyrings/${host}.gpg"
    local repo_file="/etc/apt/sources.list.d/${host}.list"
    local __repo_link="deb [arch=$__arch signed-by=$keyring] $__repo_base_link $__version_name main"

    # Clean up legacy apt-key entries from /etc/apt/trusted.gpg for this host
    if [ -f /etc/apt/trusted.gpg ]; then
        for keyid in $(apt-key --keyring /etc/apt/trusted.gpg list 2>/dev/null | grep -B1 -i "$host" | grep -oE '[A-F0-9]{8,}' || true); do
            [ -n "$keyid" ] && apt-key --keyring /etc/apt/trusted.gpg del "$keyid" 2>/dev/null || true
        done
    fi

    # Remove any conflicting legacy source files for this host (without signed-by or with different signed-by)
    for f in /etc/apt/sources.list.d/*.list /etc/apt/sources.list.d/*.sources; do
        [ -f "$f" ] || continue
        if grep -q "$host" "$f" 2>/dev/null; then
            if ! grep -q "signed-by=$keyring" "$f" 2>/dev/null; then
                func_print_info_message "Removing conflicting legacy source: $f"
                rm -f "$f"
            fi
        fi
    done

    # Also remove from main sources.list if present
    if grep -q "$host" /etc/apt/sources.list 2>/dev/null; then
        func_print_info_message "Removing $host entries from /etc/apt/sources.list"
        sed -i "/$host/d" /etc/apt/sources.list 2>/dev/null || true
    fi

    grep -Fh "$__repo_link" "$repo_file" > /dev/null 2>&1
    if [ "$?" != "0" ]
    then
        mkdir -p /etc/apt/keyrings
        # attempt to download gpg key and install as a keyring
        if curl -fsSL "${__repo_base_link}/gpg" | gpg --dearmor | sudo tee "$keyring" >/dev/null 2>&1; then
            echo "$__repo_link" | sudo tee "$repo_file" >/dev/null 2>&1
            if [ "$?" == "0" ]; then
                func_print_ok_message "repo add: $__repo_link"
            else
                func_print_fail_message "repo add: $__repo_link"
            fi
        else
            func_print_fail_message "repo add (key retrieval failed): $__repo_base_link"
        fi
    else
      func_print_info_message "repo already exists: $__repo_link"
    fi
}

function apt_group_install_auto_yes() {
    local __package_list="$1"
    local __extra_apt_opts="$2"

    local __pkg_to_inst=""
    for __pkg_to_inst in $__package_list; do
        apt_install_auto_yes "$__pkg_to_inst" "$__extra_apt_opts"
    done
}

function apt_install_auto_yes() {
    local __package_name="$1"
    local __extra_apt_opts="$2"

    if [ ! -z "$__package_name" ]; then
        # place any extra apt options before the package name so flags like --no-install-recommends are applied
        sudo DEBIAN_FRONTEND=noninteractive apt install -y $__extra_apt_opts "$__package_name"
        func_print_ok_fail_on_ret_code "$?" "install_apt $__package_name"
    else
        func_print_info_message "install skipped for empty package name"
    fi
}

function apt_update() {
    local tries=0
    local rc=1
    until [ $tries -ge 3 ]; do
        sudo apt-get update && { rc=0; break; } || rc=$?
        tries=$((tries+1))
        sleep 5
    done
    func_print_ok_fail_on_ret_code "$rc" "apt_update"
}

function apt_upgrade() {
    apt_update
    sudo apt-get upgrade -y
    func_print_ok_fail_on_ret_code "$?" "apt_upgrade"
}

function custom_reboot() {
    # comment out the line below to stop reboots, for testing
    sudo sync && sudo reboot $1
    echo ""
}

# Stop snap from doing anything (refreshes, installs, transitional debs pulling
# snaps in) without purging it yet. Safe to call repeatedly and early, before
# the first apt upgrade; 1_c_snap_cleanup.sh does the full purge afterwards.
function func_block_snapd() {
    func_print_info_message "Blocking snapd (mask + apt pin) before any upgrades"
    if command -v snap >/dev/null 2>&1; then
        snap list > /root/snap_list_backup.txt 2>/dev/null || true
    fi
    sudo systemctl disable --now snapd.service snapd.socket snapd.seeded.service snapd.apparmor.service >/dev/null 2>&1 || true
    sudo systemctl mask snapd.service snapd.socket >/dev/null 2>&1 || true
    sudo tee /etc/apt/preferences.d/no-snapd > /dev/null << 'EOF'
Package: snapd
Pin: release *
Pin-Priority: -1
EOF
    func_print_ok_message "snapd blocked"
}

# Download a .deb and install it with apt so dependencies are resolved.
function func_install_deb_from_url() {
    local __name="$1"
    local __url="$2"
    local __tmp
    __tmp=$(mktemp --suffix=.deb)
    if curl -fsSL "$__url" -o "$__tmp"; then
        chmod 644 "$__tmp"
        sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$__tmp"
        func_print_ok_fail_on_ret_code "$?" "deb_install: $__name"
    else
        func_print_fail_message "download failed: $__name ($__url)"
    fi
    rm -f "$__tmp"
}

