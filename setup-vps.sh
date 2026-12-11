#!/usr/bin/env bash
# Ubuntu VPS initial setup: admin user, swap, firewall, fail2ban, journal limits.
# Usage:
#   sudo bash setup-vps.sh [ADMIN_USER] [--skip-firewall] [--upgrade]
# Examples:
#   sudo bash setup-vps.sh deploy
#   sudo bash setup-vps.sh deploy --skip-firewall --upgrade
set -euo pipefail

ADMIN_USER="${1:-deploy}"
SKIP_FIREWALL=0
UPGRADE=0
for arg in "$@"; do
  case "$arg" in
    --skip-firewall) SKIP_FIREWALL=1 ;;
    --upgrade) UPGRADE=1 ;;
  esac
done

log() { printf '\n==> %s\n' "$*"; }

if [[ "$(id -u)" -ne 0 ]]; then
  echo "ERROR: run this script as root (sudo bash setup-vps.sh ...)" >&2
  exit 1
fi

if ! grep -qi ubuntu /etc/os-release; then
  echo "WARNING: Ubuntu was not detected in /etc/os-release; continuing anyway." >&2
fi

export DEBIAN_FRONTEND=noninteractive

log "Updating package lists"
apt-get update -y

if [[ "$UPGRADE" -eq 1 ]]; then
  log "Upgrading installed packages"
  apt-get upgrade -y
fi

log "Installing base packages"
apt-get install -y ca-certificates curl wget git htop tmux ufw fail2ban unattended-upgrades

log "Creating admin user (passwordless sudo group member is NOT granted by default)"
if id "$ADMIN_USER" &>/dev/null; then
  echo "User '$ADMIN_USER' already exists."
else
  adduser --disabled-password --gecos "" "$ADMIN_USER"
  echo "Set a password later with: passwd $ADMIN_USER"
fi
usermod -aG sudo "$ADMIN_USER"

# Copy the invoking user's SSH authorized_keys (or root's) to the new admin,
# so key-based login keeps working after the first setup.
SRC_KEYS=""
if [[ -n "${SUDO_USER:-}" && -f "/home/$SUDO_USER/.ssh/authorized_keys" ]]; then
  SRC_KEYS="/home/$SUDO_USER/.ssh/authorized_keys"
elif [[ -f /root/.ssh/authorized_keys ]]; then
  SRC_KEYS="/root/.ssh/authorized_keys"
fi
if [[ -n "$SRC_KEYS" ]]; then
  install -d -m 700 -o "$ADMIN_USER" -g "$ADMIN_USER" "/home/$ADMIN_USER/.ssh"
  install -m 600 -o "$ADMIN_USER" -g "$ADMIN_USER" "$SRC_KEYS" "/home/$ADMIN_USER/.ssh/authorized_keys"
  log "Copied SSH keys from $SRC_KEYS to $ADMIN_USER"
else
  echo "WARNING: no authorized_keys found to copy; add your public key manually before disabling password login."
fi

log "Checking swap (adds a 2 GiB swapfile on machines with no swap and < 4 GiB RAM)"
if swapon --show | grep -q .; then
  echo "Swap already active."
else
  RAM_KB=$(awk '/MemTotal:/ {print $2}' /proc/meminfo)
  if [[ "$RAM_KB" -lt 4194304 ]]; then
    fallocate -l 2G /swapfile
    chmod 600 /swapfile
    mkswap /swapfile >/dev/null
    swapon /swapfile
    grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
    echo "2 GiB swapfile created and persisted in /etc/fstab."
  else
    echo "No swap, but RAM is >= 4 GiB; skipping swapfile creation."
  fi
fi

if [[ "$SKIP_FIREWALL" -eq 1 ]]; then
  log "Firewall skipped (--skip-firewall). Open port 22 in your provider's panel / cloud firewall."
else
  log "Enabling UFW (OpenSSH allowed first)"
  ufw allow OpenSSH
  ufw --force enable
  ufw status verbose || true
fi

log "Enabling fail2ban and unattended security upgrades"
systemctl enable --now fail2ban || echo "WARNING: fail2ban could not be started."
printf 'Unattended-Upgrade::Automatic-Reboot "false";\n' > /etc/apt/apt.conf.d/99-no-auto-reboot
systemctl enable --now unattended-upgrades.service || echo "WARNING: unattended-upgrades could not be started."

log "Limiting journal size to 200M (protects small disks)"
install -d /etc/systemd/journald.conf.d
printf '[Journal]\nSystemMaxUse=200M\n' > /etc/systemd/journald.conf.d/storage.conf
systemctl restart systemd-journald || true

cat <<EOF

DONE.

Next steps:
1. Test key login as the new user from your machine:
     ssh -i YOUR_KEY $ADMIN_USER@SERVER_IP
2. Only after that works, consider disabling password login in
   /etc/ssh/sshd_config (PasswordAuthentication no) and run:
     sudo sshd -t && sudo systemctl restart ssh
3. Provider/cloud firewall (for example an OCI security list or a hosting
   panel firewall) is managed outside this VM; make sure port 22 is allowed
   there as well. On Oracle Cloud images, prefer --skip-firewall and manage
   the built-in iptables rules instead of enabling UFW.
EOF
