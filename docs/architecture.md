# ZeroLab Architecture

## 1. Network Segmentation & IPAM

ZeroLab isolates workloads across three dedicated Docker bridge networks plus the host-level WireGuard interface (`wg0`):

| Network / Interface | Bridge / Device | Subnet / CIDR | Internet Egress | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| **WireGuard VPN** | `wg0` (host netns) | `10.8.0.0/24` (`fd08:4242:4242::/64`) | Routed via `wg-easy` | Encrypted client tunnel (`51820/udp`) |
| `dns_net` | `br-zerolab-dns` | `172.28.10.0/24` | Yes (Unbound root queries & gravity lists) | Unbound (`172.28.10.20`) <-> Pi-hole (`172.28.10.10`) |
| `proxy_net` | `br-zerolab-proxy` | `172.28.20.0/24` | Yes (Certbot DNS-01 & alert webhooks) | NPM (`172.28.20.10`) <-> Pi-hole UI (`172.28.20.11`), Monitoring (`172.28.20.20`), `wg-easy` (`172.28.20.1:51821`) |
| `monitoring_net` | `br-zerolab-mon` | `172.28.30.0/24` | **No (`internal: true`)** | Isolated monitoring plane |

---

## 2. End-to-End Request Flow

```mermaid
sequenceDiagram
    autonumber
    participant C as VPN Client (10.8.0.2)
    participant WG as wg0 (10.8.0.1)
    participant PH as Pi-hole v6 (172.28.10.10)
    participant UB as Unbound (172.28.10.20)
    participant NPM as NPM (172.28.20.10)
    participant APP as Internal Service

    C->>WG: Encrypted UDP 51820 packet
    WG->>PH: DNS query (pihole.home.arpa)
    PH-->>C: 172.28.20.10 (FTLCONF_dns_hosts)

    C->>WG: DNS query (example.com)
    WG->>PH: Check blocklists (0.0.0.0 if blocked)
    PH->>UB: Forward to 172.28.10.20#5335
    UB->>UB: Iterative QNAME-minimised lookup + DNSSEC
    UB-->>PH: Validated response (AD flag)
    PH-->>C: Resolved IP

    C->>WG: HTTPS https://pihole.home.arpa
    WG->>NPM: Routed via wg0 -> br-zerolab-proxy (443)
    NPM->>APP: TLS terminated, proxied over internal bridge
    APP-->>C: HTTPS response
```

---

## 3. Solving the Docker / UFW Bypass Problem

### The Problem
By default, when Docker publishes a container port (`-p 8080:80`), `dockerd` writes `DNAT` rules into `nat/PREROUTING` and `ACCEPT` rules into the `DOCKER` chain inside `filter/FORWARD`. Because `UFW` only filters host-bound traffic in `INPUT` (and `FORWARD` rules evaluated *after* or bypassed by `DOCKER`), **UFW rules like `ufw deny 8080` are completely ignored for published Docker containers**.

### ZeroLab's Two-Layer Solution
1. **Never bind container ports to `0.0.0.0`:**
   - Pi-hole DNS binds only `127.0.0.1:53` (host probes) and listens natively on `dns_net` (`172.28.10.10:53`) for VPN clients.
   - NPM Admin API binds only `127.0.0.1:8181` (Ansible API automation).
   - `wg-easy` Web UI sets `HOST=172.28.20.1` (the `br-zerolab-proxy` gateway IP).
   - Unbound, Beszel, and Uptime Kuma publish **zero** host ports.
2. **Persistent `DOCKER-USER` iptables/ip6tables chain (`zerolab-docker-user.service`):**
   Docker guarantees `DOCKER-USER` is evaluated *before* `DOCKER` in `FORWARD`. ZeroLab installs a systemd unit bound to `docker.service` that enforces:
   - `RETURN` for `RELATED,ESTABLISHED` (allows container-initiated replies such as Unbound -> root DNS).
   - `RETURN` for `-i wg0`, `-i lo`, and `-i br-zerolab-+`.
   - `DROP` for all remaining packets entering `-i <public_interface>` targeting Docker bridges.

---

## 4. Why `home.arpa` Instead of `.local`

`group_vars/all.yml` defaults `internal_domain` to **`home.arpa`** (standardized by **RFC 8375** specifically for residential/homelab networks). Using `.local` violates **RFC 6762** (Multicast DNS / Avahi / Bonjour), causing macOS, Linux (`nss-mdns`), and iOS clients to send queries to multicast `224.0.0.251:5353` instead of the WireGuard Pi-hole resolver, leading to intermittent resolution failures and 5-second timeouts.

---

## 5. Major Version Design Notes (Pi-hole v6 & `wg-easy` v15)

- **Pi-hole v6 (`2026.11.0`):** Replaced Lighttpd/PHP with an embedded `pihole-FTL` webserver and `pihole.toml`. Legacy v5 environment variables (`WEBPASSWORD`, `DNS1`, `DNS_LISTENING_MODE`) are replaced by `FTLCONF_webserver_api_password`, `FTLCONF_dns_upstreams`, `FTLCONF_dns_listeningMode=ALL` (required so `10.8.0.x` WireGuard clients traversing `br-zerolab-dns` are not rejected as non-local), and multiline `FTLCONF_dns_hosts`.
- **`wg-easy` v15 (`15.5.0`):** Replaced v14's `WG_HOST`/`PASSWORD_HASH` env vars with a SQLite backend and one-shot `INIT_*` variables (`INIT_ENABLED`, `INIT_USERNAME`, `INIT_PASSWORD`, `INIT_HOST`, `INIT_PORT`, `INIT_DNS`, paired `INIT_IPV4_CIDR` + `INIT_IPV6_CIDR`, `INIT_ALLOWED_IPS`). ZeroLab runs `wg-easy` in `network_mode: host` so `wg0` lives directly on the host kernel (enabling native UFW `strict` SSH rules without double-NAT) and automatically removes `INIT_PASSWORD` from `.env` and `docker-compose.yml` right after `wg0.db` is initialized.
