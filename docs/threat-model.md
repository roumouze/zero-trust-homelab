# Threat Model — ZeroLab

## 1. Protected Assets
1. **Host OS & Root Privileges:** SSH access, sudoers, Docker daemon socket, kernel network stack.
2. **VPN Private Keys & Client Peers:** `/opt/zerolab/wg-easy/wg0.db` and WireGuard interface keys.
3. **Internal Admin Control Planes:** Nginx Proxy Manager, Pi-hole v6, `wg-easy`, Beszel / Uptime Kuma.
4. **TLS Private Keys & Vault Secrets:** Internal Root CA (`zerolab-ca.key`), wildcard key, API tokens, Restic passphrase.
5. **Client DNS Privacy & Integrity:** Prevention of DNS spoofing, open-resolver amplification, and unencrypted upstream leaks.

## 2. Threat Actors Considered
- **Opportunistic Internet Scanners & Botnets:** Automated SSH brute-force, container port scanning, DNS amplification probes, and exposed admin-panel exploitation (Shodan/Masscan).
- **On-Path / ISP Network Adversaries:** Passive DNS monitoring or BGP/DNS hijacking between the host and resolvers (mitigated by local recursive Unbound + DNSSEC validation or optional DoT).
- **Compromised Single Container:** Lateral movement from an exposed parser/UI container toward the host or neighboring workloads.

## 3. Attack Surface: Before vs. After

| Surface | Fresh Cloud VM (Before) | ZeroLab Hardened (After) |
| :--- | :--- | :--- |
| **SSH** | Port `22/tcp` open globally, often password-enabled, root permitted | Key-only auth, `PermitRootLogin no`, custom port, Fail2Ban; **`0` public SSH ports** in `ssh_mode=strict` |
| **Docker Containers** | Ports bound to `0.0.0.0` bypass UFW | No `0.0.0.0` admin/DNS bindings + `DOCKER-USER` WAN `DROP` |
| **DNS (`53/tcp,udp`)** | Potential open resolver or unencrypted ISP DNS | VPN-only (`172.28.10.10` + `127.0.0.1`), Unbound DNSSEC + QNAME minimisation |
| **Admin Dashboards** | HTTP on public IP / default creds | HTTPS-only inside `wg0` (`*.home.arpa`), random Vault-managed passwords |
| **Container Privileges** | Default caps, writable rootfs, unrestricted resources | `no-new-privileges`, `cap_drop: ALL`, `read_only` where supported, CPU/RAM/PID limits |

## 4. What "Zero-Trust" Means Here (and Explicit Non-Goals)

**What ZeroLab enforces:**
- **Never trust the public network:** Zero admin services are reachable without cryptographically authenticated WireGuard peer keys.
- **Least privilege across layers:** Unprivileged non-root execution where possible (`unbound` UID 1000), `cap_drop: ALL`, isolated Docker bridge planes, and default-off `docker.sock`.
- **Verify every claim:** Post-deploy assertions and external `nmap` scans prove the exposed surface matches policy.

**What ZeroLab does NOT protect against:**
- **Compromised WireGuard Client Endpoint:** If an attacker steals a laptop/phone with an active WireGuard peer config (and admin passwords), they gain tunnel access to admin dashboards. *Mitigation:* Use OS disk encryption, screen locks, and per-device peer keys so individual peers can be revoked immediately.
- **Malicious VPS Provider / Hypervisor Compromise:** The host cloud provider has physical/hypervisor access to memory and unencrypted disks.
- **Upstream Image / Kernel Zero-Days:** Pinned tags and Trivy scans reduce drift, not unknown 0-days inside `wg-easy`, `pihole`, or Linux kernel WireGuard.
- **Volumetric UDP DDoS:** UDP `51820` must remain open on the WAN interface; volumetric floods require upstream ISP/provider DDoS scrubbing.
