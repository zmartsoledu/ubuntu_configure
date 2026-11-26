# Post-install automation (layered system build)

These scripts assume you have completed the unattended Ubuntu 24.04 installation defined in `pre_install/`. Copy this folder onto the freshly installed machine (e.g., via USB or git) and run the scripts in order. Each stage adds a discrete layer so you can stop once your requirements are met.

> Run every script with `sudo ./script_name.sh`. Many actions reboot the system; follow the prompts.

## Stage 1 – Secure server baseline

1. `1_a_user_psswd_mods.sh`
   - Enforce `/bin/sh -> bash`, set timezone, and configure the real admin user.
   - Auto-detects the primary sudoer (first UID ≥ 1000) and the active hostname, only reading the stored LUKS passphrase/user defaults from `post_install/defaults_override.env` (or `defaults.env` if no override exists) so you no longer have to babysit duplicate `DEFAULT_*` values.
   - Lets you create or reuse a sudoer, immediately reset that account’s password, rename the host, rotate the LUKS passphrase, optionally remove the bootstrap account (deleting it outright when possible or writing `remove_bootstrap_user.sh` next to the scripts so Stage 1_b—or you manually—can finish the job), and launch `luks_autounlock.sh` for USB/YubiKey unlock.
2. *(After reboot, log in as the new admin; any deferred bootstrap-user removal will be handled automatically when you run 1_b.)*
3. `1_b_upgrade_after_first_boot.sh`
   - Runs `remove_bootstrap_user.sh` automatically if it exists, blocks snapd (masks its units and pins it at `Pin-Priority: -1` via `func_block_snapd`) so the upgrade cannot refresh or pull in snaps, then performs the full system upgrade + firmware refresh.
   - Configures NetworkManager/netplan early via `netplan_nm.sh` (backups original configs with _ suffix for easy recovery).
4. `1_c_snap_cleanup.sh`
   - Stops every snapd unit/socket, backs up `snap list`, purges each snap (core snaps included), removes snapd/flatpak packages, pins them at `Pin-Priority: -1`, moves Firefox/Thunderbird profiles out of `~/snap` into `~/.mozilla` / `~/.thunderbird` first, cleans all snap/flatpak directories, deletes the PATH hook, and reloads systemd units so nothing snap-related lingers.
5. `1_d_server_extras.sh`
   - Installs foundational tooling plus Azure CLI (`azure.sh`, Microsoft apt repo), GitHub CLI (`github_cli.sh`, GitHub's apt repo), GitHub Copilot CLI (`copilot`) and the baseline Wi-Fi/Bluetooth stack (wireless-tools, firmware, bluez) so every server starts with networking hardware ready.

## Stage 2 – Graphics preparation

- `2_pre_graph.sh`
  - Detects Intel Arc / NVIDIA / AMD GPUs and invokes `graphics_card.sh` accordingly.
  - Handles firmware, kernel modules, and driver repos.

## Stage 3 – Desktop, networking, and productivity

1. `gnome_desktop.sh`
   - Installs the minimal Ubuntu desktop stack without snaps or flatpak dependencies.
2. `3_post_graph.sh`
   - Switches to NetworkManager, installs fonts, the VS Code apt repo, Microsoft Edge, and vendor-supplied builds of Postman and Draw.io.
   - Runs `snap_replacements.sh core`, which installs apt or vendor-official replacements for apps Ubuntu ships as snaps: Firefox and Thunderbird (Mozilla team PPA, pinned above the snap transitional debs, plus an AppArmor override so Firefox can use its newer `~/.config/mozilla` profile folder), ffmpeg, pdftk-java, PowerShell (Microsoft repo), Slack, Discord and Telegram.
   - The stage also runs `ai_development_tools.sh`, which installs Codex, GitHub Copilot, and Claude Code CLIs; Cursor; and the official ChatGPT/Codex and Claude desktop apps, and sets both desktop apps to start at login (`/etc/xdg/autostart`; a same-named file in `~/.config/autostart` overrides it per user). Every AI product is best-effort: failures are written to `install.log` and the stage continues.
3. `general.sh` & `docker.sh`
   - `docker.sh` installs Ubuntu's `docker.io` (removing the Docker snap if present, since the snap can't bind-mount host paths such as `/opt`). `chrome.sh` re-enables Google's apt repo after Ubuntu release upgrades so Chrome keeps updating.
   - Already covered for server usage, but rerun if you skipped them earlier and now need desktop conveniences.

## Replacing snap apps on an existing machine

`sudo ./snap_replacements.sh all` installs every snap replacement above in one go. Run it after `1_c_snap_cleanup.sh` (or after disabling snapd by hand) on a machine that already lost its snap apps. LXD, microk8s, Multipass and Canonical Livepatch are snap-only and have no replacement here; use `docker.sh`, `vagrant.sh`, `virtualbox.sh` or `libvirt_kvm.sh` instead. GitHub Copilot has no Linux desktop app; `ai_development_tools.sh` installs its CLI, and the VS Code extension covers the editor.

## Stage 4 – Optional desktop applications

- `4_graph_optionals.sh`
  - Runs `snap_replacements.sh optional` for Shotcut, cool-retro-term, magic-wormhole, speedtest-cli, Teams for Linux, Azure Storage Explorer and doctl.
  - Adds communication tools, media utilities, Arduino, and the supported Linux mBlock experience. `mblock.sh` invokes the reusable `mlink.sh` installer and adds an application launcher for the Linux-supported web editor. `mlink.sh` follows Makeblock's latest-package redirect, validates the downloaded Debian package, and logs upstream failures without stopping the stage. Edit the script to tailor the list before executing.

## Stage 5 – Laptop extras

- `5_laptop_extras.sh`
  - Layers laptop niceties (TLP tuning, Wi-Fi power-saving, Bluetooth UI helpers, suspend tweaks, brightness rules, etc.) on top of the baseline drivers established in Stage 1.

## Optional hardening & convenience scripts

- `check_sshd_status.sh` – Confirms SSH is disabled once setup is complete.
- `bash_aliases`, `groups.sh`, `nm_dns.sh`, etc. – Small helpers you can source or run as needed.
- `luks_autounlock.sh` – Re-runnable helper if you skipped USB/YubiKey auto-decrypt earlier.

## Recommended verification

After each stage, validate the state before continuing:

```bash
# Stage 1
systemctl status ssh
sudo docker compose version
command -v snap >/dev/null && echo "snap still present"
command -v flatpak >/dev/null && echo "flatpak still present"

# Stage 3
nmcli device
code --version
cursor --version
codex --version
copilot --version
claude --version

# Stage 5
tlp-stat -s
```

For more context on what each script installs, open it in an editor or consult the project wiki. Feel free to comment out sections you do not need before executing.
