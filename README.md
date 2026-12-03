# ZeroLab — One-Click Zero-Trust Homelab Stack

**ZeroLab** turns a fresh Ubuntu 22.04/24.04 or Debian 12 VM/VPS into a hardened, zero-trust personal infrastructure stack with a single command (`ansible-playbook site.yml --ask-vault-pass`).

Nothing is exposed to the public Internet except a single encrypted **WireGuard UDP port (`51820/udp`)** (plus key-only SSH during initial bootstrap, optionally locked down exclusively to the VPN tunnel in `strict` mode). Every admin dashboard—Pi-hole, Nginx Proxy Manager, `wg-easy`, and monitoring—is reachable **only** inside the WireGuard tunnel over HTTPS.

---

## Key Features

- **Zero-Trust Network Surface:** Deny-all UFW firewall + persistent `DOCKER-USER` iptables chain blocking Docker's automatic NAT bypass + zero `0.0.0.0` admin port bindings.
- **Lockout-Protected SSH Hardening:** Supports `bootstrap` (key-only, non-root, modern KEX/ciphers, Fail2Ban, Ubuntu 24.04 `ssh.socket`-aware) and `strict` (SSH reachable **only** over `wg0`), guarded by preflight checks and an automatic timed `systemd-run` UFW rollback.
- **Private Recursive DNS:** **Pi-hole v6** (`FTLCONF_*`) chained to **Unbound** (recursive root resolution, DNSSEC validation, QNAME minimisation, DNS rebinding protection, optional DoT fallback) with `systemd-resolved` stub conflict handled cleanly.
- **Automated Internal HTTPS & DNS:** Services list in `group_vars/all.yml` automatically generates Pi-hole local DNS records (`*.home.arpa`, RFC 8375) and Nginx Proxy Manager HTTPS Proxy Hosts using either an **Ansible-generated Internal CA** or **Let's Encrypt DNS-01** (port 80 never opened).
- **Selectable Observability & Encrypted Backups:** Switch between **Beszel** (over a private Unix socket, `docker.sock` unmounted by default) and **Uptime Kuma**, plus optional daily encrypted **Restic** backups with Telegram/Discord failure alerts.
- **Supply-Chain & Quality Gates:** Every container image and Ansible collection is strictly pinned (never `:latest`), validated by `yamllint`, `ansible-lint` (production profile), `gitleaks`, `Trivy`, Renovate, and a real-VM Molecule Vagrant suite.

---

## Architecture & Traffic Flow

```mermaid
flowchart LR
    Client["Client Device<br/>(WireGuard Tunnel)"] -->|UDP 51820| WG["wg-easy v15<br/>(host netns -> wg0 10.8.0.1/24)"]
    Internet((Public Internet)) -.->|TCP ssh_port: bootstrap only<br/>DROPPED in strict mode| SSHD["Host sshd"]
    Internet -.->|All other ports| DROP["UFW + DOCKER-USER DROP"]

    WG -->|wg0 -> 172.28.10.10:53| Pihole["Pi-hole v6<br/>(dns_net: 172.28.10.10)"]
    Pihole -->|172.28.10.20:5335<br/>DNSSEC + QNAME min| Unbound["Unbound Recursive<br/>(dns_net: 172.28.10.20)"]
    Unbound -->|UDP/TCP 53| Roots((DNS Root Servers))

    WG -->|wg0 -> 172.28.20.10:443<br/>HTTPS *.home.arpa| NPM["Nginx Proxy Manager<br/>(proxy_net: 172.28.20.10)"]
    NPM --> PiholeUI["pihole.home.arpa (:8080)"]
    NPM --> WGUI["wg.home.arpa (172.28.20.1:51821)"]
    NPM --> StatusUI["status.home.arpa (Beszel / Uptime Kuma)"]
    NPM --> NPMUI["npm.home.arpa (127.0.0.1:81)"]
```

See [docs/architecture.md](docs/architecture.md) for network segmentation details, IPAM tables, and Docker/UFW deep-dive.

---

## Quick Start (5-Minute Path)

### 1. Prerequisites (Control Node)
- Python 3.10+, `ansible-core >= 2.17`, `openssl`, `git`
- Target VM/VPS running **Ubuntu 22.04**, **Ubuntu 24.04**, or **Debian 12** with an SSH key configured for your initial user.

```bash
git clone https://github.com/<your-user>/zero-trust-homelab.git
cd zero-trust-homelab
ansible-galaxy collection install -r requirements.yml
```

### 2. Configure Inventory & Vault Secrets
```bash
cp inventory.example.ini inventory.ini
# Edit inventory.ini with your VM's IP, initial SSH port (22), and initial user (e.g. ubuntu)

cp group_vars/vault.yml.example group_vars/vault.yml
./scripts/rotate-secrets.sh group_vars/vault.yml   # prints strong 256-bit passwords
# Paste generated passwords into group_vars/vault.yml, then encrypt:
ansible-vault encrypt group_vars/vault.yml
```

Review `group_vars/all.yml` (`zerolab_timezone`, `ssh_port`, `internal_domain`, `monitoring_choice`, `tls_mode`).

### 3. Deploy & Verify
```bash
ansible-playbook site.yml --ask-vault-pass
```

Update `inventory.ini` to use `ansible_port=2222` and `ansible_user=zerolab` for future idempotence runs:
```bash
ansible-playbook site.yml --ask-vault-pass   # second run reports changed=0
```

### 4. Prove Zero External Exposure
From an external machine **outside** the VPN:
```bash
./scripts/verify-from-outside.sh <SERVER_PUBLIC_IP> 2222 51820 bootstrap
```

### 5. Add Your First VPN Client & Lock Down SSH (Optional)
Follow [scripts/add-client-howto.md](scripts/add-client-howto.md) to create a WireGuard peer and trust `zerolab-ca.crt`. Once VPN connectivity is verified, switch SSH to `strict` mode (accessible **only** via `10.8.0.1` over `wg0`):
```bash
ansible-playbook site.yml --tags hardening,verify -e ssh_mode=strict --ask-vault-pass
```

---

## Creating a Test VM (Multipass, VirtualBox/Vagrant, or VPS)

- **Multipass (fast local Linux VM):**
  ```bash
  multipass launch 24.04 --name zerolab-test --cpus 2 --memory 2G --disk 20G
  multipass info zerolab-test   # grab IPv4 address for inventory.ini
  ```
- **Vagrant + VirtualBox / libvirt (automated Molecule test suite):**
  ```bash
  pip install "molecule-plugins[vagrant]"
  make molecule
  ```
- **Cloud VPS (Hetzner / DigitalOcean / Oracle / Vultr):**
  Deploy an Ubuntu 24.04 or Debian 12 instance with your SSH public key, and allow `2222/tcp` (bootstrap only) + `51820/udp` in any upstream cloud security group.

---

## Screenshots (Placeholders)

| Dashboard | URL (VPN-Only) | Preview |
| :--- | :--- | :--- |
| **WireGuard (`wg-easy` v15)** | `https://wg.home.arpa` | `<!-- ![wg-easy](docs/images/wg-easy.png) -->` |
| **Pi-hole v6 + Unbound** | `https://pihole.home.arpa` | `<!-- ![pihole](docs/images/pihole.png) -->` |
| **Nginx Proxy Manager** | `https://npm.home.arpa` | `<!-- ![npm](docs/images/npm.png) -->` |
| **Beszel / Uptime Kuma** | `https://status.home.arpa` | `<!-- ![monitoring](docs/images/monitoring.png) -->` |

---

## Documentation

- [Architecture & Network Design](docs/architecture.md)
- [Threat Model](docs/threat-model.md)
- [Security Decisions & CIS Mapping](docs/security-decisions.md)
- [Operations Runbook (Alerts, Backups, Rotation)](docs/runbook.md)
- [Troubleshooting Guide](docs/troubleshooting.md)

---

## Limitations & Roadmap

- **Limitations:** Single-node architecture; requires a host kernel supporting WireGuard (`5.6+` built-in on Ubuntu 22.04+/Debian 12); `tls_mode=internal_ca` requires trusting `zerolab-ca.crt` once per client device.
- **Roadmap:** CrowdSec bouncer integration, automated off-site S3/B2 Restic target preset, and optional Authelia/OIDC forward-auth middleware in NPM.
