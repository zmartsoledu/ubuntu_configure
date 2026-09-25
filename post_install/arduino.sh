#!/bin/bash
set -e

if [ "$(id -u)" != "0" ]; then
    echo "EXIT[ERR]: need to run as root, exiting"
    exit 1
fi

source ./common_bash_funcs.sh

ARDUINO_INSTALL_DIR="/opt/arduino-ide"
ARDUINO_YAML_URL="https://downloads.arduino.cc/arduino-ide/stable-linux.yml"
MAKEBLOCK_LIB_URL="https://github.com/Makeblock-official/Makeblock-Libraries.git"

TMP_DIR=$(mktemp -d)
TARGET_USER="${SUDO_USER:-root}"
TARGET_HOME=$(eval echo "~$TARGET_USER")
SKETCHBOOK_DIR="$TARGET_HOME/Arduino"
LIB_DIR="$SKETCHBOOK_DIR/libraries"

func_print_info_message "Using target user: $TARGET_USER"
func_print_info_message "Temporary directory: $TMP_DIR"

# -------------------------------------------------------------------
# prerequisites
# -------------------------------------------------------------------
#apt_update
apt_group_install_auto_yes "ca-certificates wget curl git"

update-ca-certificates
func_print_ok_message "ca-certificates updated"

cd "$TMP_DIR"

# -------------------------------------------------------------------
# resolve latest Arduino IDE download URL
# -------------------------------------------------------------------
func_print_info_message "Resolving latest Arduino IDE download URL"

ARDUINO_APPIMAGE=$(curl -s "$ARDUINO_YAML_URL" | grep -E '^path:' | awk '{print $2}')

if [ -z "$ARDUINO_APPIMAGE" ]; then
    func_print_fail_message "Failed to extract Arduino IDE AppImage name from YAML"
    func_print_dbg_message "$(curl -s "$ARDUINO_YAML_URL")"
    exit 1
fi

ARDUINO_DL_URL="https://downloads.arduino.cc/arduino-ide/${ARDUINO_APPIMAGE}"

func_print_ok_message "Resolved Arduino IDE AppImage: $ARDUINO_APPIMAGE"
func_print_dbg_message "$ARDUINO_DL_URL"


# -------------------------------------------------------------------
# download
# -------------------------------------------------------------------
func_print_info_message "Downloading Arduino IDE"

wget --https-only \
     --max-redirect=20 \
     --progress=bar:force \
     -O arduino.AppImage \
     "$ARDUINO_DL_URL"

func_print_ok_fail_on_ret_code "$?" "download Arduino IDE"

# -------------------------------------------------------------------
# install
# -------------------------------------------------------------------
func_print_info_message "Installing Arduino IDE to $ARDUINO_INSTALL_DIR"

rm -rf "$ARDUINO_INSTALL_DIR"
mkdir -p "$ARDUINO_INSTALL_DIR"
mv arduino.AppImage "$ARDUINO_INSTALL_DIR/arduino-ide.AppImage"

func_print_ok_fail_on_ret_code "$?" "install Arduino IDE AppImage"

chown -R root:root "$ARDUINO_INSTALL_DIR"
chmod 755 "$ARDUINO_INSTALL_DIR/arduino-ide.AppImage"

func_print_ok_message "permissions fixed for Arduino IDE"

# -------------------------------------------------------------------
# create wrapper script with --no-sandbox flag
# -------------------------------------------------------------------
cat > "$ARDUINO_INSTALL_DIR/arduino-ide" << 'EOF'
#!/bin/bash
exec /opt/arduino-ide/arduino-ide.AppImage --no-sandbox "$@"
EOF
chmod 755 "$ARDUINO_INSTALL_DIR/arduino-ide"

func_print_ok_message "wrapper script created"

# -------------------------------------------------------------------
# PATH update (idempotent)
# -------------------------------------------------------------------
if ! grep -q "$ARDUINO_INSTALL_DIR" "$TARGET_HOME/.bashrc"; then
    echo "export PATH=$ARDUINO_INSTALL_DIR:\$PATH" >> "$TARGET_HOME/.bashrc"
    func_print_ok_message "Arduino IDE added to PATH for $TARGET_USER"
else
    func_print_info_message "Arduino IDE already in PATH"
fi

# -------------------------------------------------------------------
# serial permissions
# -------------------------------------------------------------------
usermod -a -G dialout "$TARGET_USER"
func_print_ok_message "User $TARGET_USER added to dialout group"

# -------------------------------------------------------------------
# Makeblock Arduino libraries
# -------------------------------------------------------------------
func_print_info_message "Installing Makeblock Arduino libraries"

sudo -u "$TARGET_USER" mkdir -p "$LIB_DIR"
cd "$LIB_DIR"

if [ -d "Makeblock-Libraries" ]; then
    sudo -u "$TARGET_USER" git -C Makeblock-Libraries pull
    func_print_ok_fail_on_ret_code "$?" "update Makeblock-Libraries"
else
    sudo -u "$TARGET_USER" git clone "$MAKEBLOCK_LIB_URL"
    func_print_ok_fail_on_ret_code "$?" "clone Makeblock-Libraries"
fi

# -------------------------------------------------------------------
# cleanup
# -------------------------------------------------------------------
rm -rf "$TMP_DIR"
func_print_ok_message "cleanup complete"

func_print_info_message "Installation complete"
func_print_warn_message "Re-login required for dialout group to take effect"

exit 0

