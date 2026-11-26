#!/bin/bash

if [ `id -u` != "0" ]; then
	echo "EXIT[ERR]: need to run as root, exiting"
	exit -1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REMOVE_SCRIPT="${SCRIPT_DIR}/remove_bootstrap_user.sh"

source ./common_bash_funcs.sh

if [ -f "$REMOVE_SCRIPT" ]; then
	func_print_info_message "Running deferred bootstrap-user removal..."
	bash "$REMOVE_SCRIPT"
	rm -f "$REMOVE_SCRIPT"
fi

# point /bin/sh to bash
ln -sf /bin/bash /bin/sh

rm -rf err.log
# block snap before the first upgrade so it can't refresh or pull snaps in;
# 1_c_snap_cleanup.sh purges it fully after the reboot
func_block_snapd
apt_upgrade

sudo rmmod floppy >/dev/null 2>&1
echo "blacklist vga16fb" | sudo tee /etc/modprobe.d/novga16fb.conf > /dev/null 2>&1
echo "blacklist floppy" | sudo tee /etc/modprobe.d/blacklist-floppy.conf > /dev/null 2>&1
sudo dpkg-reconfigure initramfs-tools

./netplan_nm.sh || true

func_print_info_message "script end `basename "$0"`"

echo "rebooting due to apt-get upgrade"
sleep 3
custom_reboot

exit 0
