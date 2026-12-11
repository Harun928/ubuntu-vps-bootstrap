# ubuntu-vps-bootstrap

Idempotent initial setup for a fresh **Ubuntu VPS** (22.04 / 24.04), written
for small machines (1–4 GiB RAM) that are provisioned with nothing but SSH.

It does the boring first-hour work in one pass:

- creates a non-root admin user in the `sudo` group and copies SSH keys to it
- adds a persistent 2 GiB swapfile when the machine has no swap and < 4 GiB RAM
- installs base tools (`tmux`, `htop`, `curl`, `wget`, `git`, `fail2ban`,
  `unattended-upgrades`)
- enables UFW with OpenSSH allowed, and fail2ban for SSH brute-force protection
- caps the systemd journal at 200M so logs cannot fill a small disk
- enables unattended security upgrades (automatic reboot stays disabled)

## Usage

```bash
# on the server, as root:
sudo bash setup-vps.sh deploy

# options:
#   --skip-firewall   do not touch UFW (use your provider/cloud firewall)
#   --upgrade         also run apt-get upgrade -y
sudo bash setup-vps.sh deploy --skip-firewall --upgrade
```

After it finishes, test key login as the new user **before** tightening SSH:

```bash
ssh -i ~/.ssh/your_key deploy@SERVER_IP
```

## Notes

- **Provider firewall is separate.** A hosting panel firewall or a cloud
  security list (e.g. OCI) lives outside the VM. Port 22 must be allowed
  there too — this script cannot change that for you.
- **Oracle Cloud images** ship their own iptables rules managed by
  `netfilter-persistent`. On OCI prefer `--skip-firewall` and add rules with
  `iptables -I INPUT ...` + `netfilter-persistent save` instead of UFW.
- Password login is **not** disabled by this script. Disable it only after
  key login for the new user is verified.

## Türkçe özet

Taze Ubuntu VPS için ilk kurulum scripti: sudo yetkili yönetici kullanıcı +
SSH anahtarı kopyalama, RAM küçükse 2 GiB swap, UFW + fail2ban, journal
boyut sınırı ve otomatik güvenlik güncellemeleri. Bulut sağlayıcısının
kendi güvenlik duvarı VM dışındadır; 22 portunun orada da açık olması gerekir.

## License

MIT
