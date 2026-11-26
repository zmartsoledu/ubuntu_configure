#!/bin/bash

if [ `id -u` != "0" ]; then
	echo "EXIT[ERR]: need to run as root, exiting"
	exit -1
fi

source ./common_bash_funcs.sh

echo -e "\nupdate and install main apt packages\n"
apt_upgrade

# Install from apt - NO SNAPS
apt_group_install_auto_yes "gimp \
ghex \
vlc \
simplescreenrecorder \
libdvdnav4 \
gstreamer1.0-plugins-bad \
gstreamer1.0-plugins-ugly \
libdvd-pkg \
ubuntu-restricted-extras \
network-manager-openconnect-gnome \
pavucontrol \
libcanberra-gtk-module \
clamav \
clamav-daemon \
clamtk \
safeeyes \
gnome-shell-extension-manager \
cpupower-gui \
apt-transport-tor"

# Firefox/Thunderbird come from the Mozilla PPA in snap_replacements.sh (stage 3)
# Also install Microsoft Edge
./microsoft_edge.sh || func_print_warn_message "Microsoft Edge installation failed"
./arduino.sh || func_print_warn_message "Arduino installation failed"
./mblock.sh || func_print_warn_message "mBlock installation failed unexpectedly; continuing"

# Tor browser (optional)
if false; then
    sudo apt update
    apt_group_install_auto_yes "tor"
    sudo apt install -y flatpak
    flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
    flatpak install -y flathub org.torproject.torbrowser-launcher
    echo "flatpak run org.torproject.torbrowser-launcher" >> run_manually.sh
else
    echo -e "skipping tor browser installation\n"
fi

func_print_info_message "Installing optional desktop apps without flatpak..."
./snap_replacements.sh optional || func_print_warn_message "optional snap replacement apps failed; continuing"

SCRIPT_LOC=`pwd`
cd /home/$SUDO_USER

# Pylote
PYLOTE_TAR_FILE="pylote.tar.gz"
wget http://pascal.peter.free.fr/wikiuploads/$PYLOTE_TAR_FILE 2>/dev/null
if [ -f "$PYLOTE_TAR_FILE" ]; then
	tar xzf pylote.tar.gz
	chmod 755 pylote*
	chown $SUDO_USER:$SUDO_USER pylote* -R
	rm -f $PYLOTE_TAR_FILE
fi

# MS Core Fonts
apt purge -y ttf-mscorefonts-installer 2>/dev/null
TTF_DEB_FILE="/tmp/ttf-mscorefonts-installer_3.8.1_all.deb"
rm -f "$TTF_DEB_FILE"
wget -O "$TTF_DEB_FILE" http://ftp.de.debian.org/debian/pool/contrib/m/msttcorefonts/ttf-mscorefonts-installer_3.8.1_all.deb 2>/dev/null
if [ -f "$TTF_DEB_FILE" ]; then
	apt_group_install_auto_yes "$TTF_DEB_FILE"
	rm -f "$TTF_DEB_FILE"
fi



apt autoremove -y

# Fix any broken packages before reconfiguring libdvd-pkg
apt-get install -f -y || true

cd $SCRIPT_LOC
chown $SUDO_USER run_manually.sh 2>/dev/null
chmod 777 run_manually.sh 2>/dev/null

dpkg-reconfigure libdvd-pkg

echo -e "\n\n"
grep " fail:" install.log 2>/dev/null
if [ "$?" == "0" ]; then
    echo -e "above are the failed packages. if you do not need them, you can simply ignore. otherwise, you'll have to resolve those manually\n\n"
fi

func_print_info_message "script end `basename "$0"`"

echo "all the steps have been completed. now, please execute run_manually.sh in a new shell, ideally after a restart."
