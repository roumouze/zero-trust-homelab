# Troubleshooting Guide

## 1. Locked Out of SSH
**Symptoms:** `Connection refused` or `Permission denied (publickey)` after running `hardening`.

**Checks & Fixes:**
- **Automatic rollback:** If UFW dropped connectivity during `ufw.yml`, wait `ufw_rollback_timeout` seconds (default `120s`)—`zerolab-ufw-rollback.sh` restores the previous rules automatically.
- **Port changed to `2222` & user changed to `zerolab`:** Verify you are connecting with `ssh -p 2222 zerolab@<IP>` (not `ubuntu@<IP>` on port `22`).
- **Ubuntu 24.04 `ssh.socket` mismatch:** On Ubuntu 24.04+, `sshd` is socket-activated. Verify on console:
  ```bash
  sudo ss -tulnp | grep ssh
  sudo cat /etc/systemd/system/ssh.socket.d/99-zerolab.conf
  sudo systemctl daemon-reload && sudo systemctl restart ssh.socket ssh
  ```
- **Cloud-init overriding `PasswordAuthentication` / `PubkeyAuthentication`:** Confirm `/etc/ssh/sshd_config.d/00-zerolab.conf` loads *before* `50-cloud-init.conf` via `sudo sshd -T`.
- **`ssh_mode=strict` emergency recovery (cloud serial console):** Temporarily run `sudo ufw allow 2222/tcp` or inspect `sudo wg show wg0` to restore WireGuard before reverting `ssh_mode=strict`.

---

## 2. Port 53 Already in Use (`bind: address already in use`)
**Symptoms:** `zerolab-pihole` fails to start with `failed to bind port 127.0.0.1:53`.

**Checks & Fixes:**
1. Check what holds port 53:
   ```bash
   sudo ss -tulnp | grep ':53 '
   ```
2. If `systemd-resolved` (`127.0.0.53:53`) is still bound, verify `/etc/systemd/resolved.conf.d/99-zerolab.conf` contains `DNSStubListener=no`, restart `systemd-resolved`, and ensure `/etc/resolv.conf` points to `/run/systemd/resolve/resolv.conf`:
   ```bash
   sudo systemctl restart systemd-resolved
   ls -l /etc/resolv.conf
   ```

---

## 3. Docker Bypassing UFW
**Symptoms:** External `nmap` scan shows container ports open despite UFW `deny incoming`.

**Checks & Fixes:**
1. Verify no container publishes `0.0.0.0`:
   ```bash
   docker ps --format "table {{.Names}}\t{{.Ports}}"
   ```
2. Verify `DOCKER-USER` rules are loaded and `zerolab-docker-user.service` is active:
   ```bash
   sudo systemctl status zerolab-docker-user.service
   sudo iptables -S DOCKER-USER
   ```
   Expected top rules:
   `-A DOCKER-USER -m conntrack --ctstate RELATED,ESTABLISHED -j RETURN`
   `-A DOCKER-USER -i wg0 -j RETURN`
   ...
   `-A DOCKER-USER -i <PUBLIC_IFACE> -j DROP`
3. If `docker` restarted and cleared chains, run `sudo systemctl restart zerolab-docker-user.service`.

---

## 4. WireGuard Handshake Not Completing
**Symptoms:** Client connects in the app, RX bytes stay `0 B`, `wg show` shows no `latest handshake`.

**Checks & Fixes:**
1. **Upstream cloud firewall:** Ensure your cloud provider's Security Group / Network Firewall permits **UDP `51820` inbound** (UFW alone cannot open cloud-level firewalls).
2. **Wrong `Endpoint`:** Check `wg0.db` / client `.conf` `Endpoint = <PUBLIC_IP>:51820` matches the server's actual public IP.
3. **Container & kernel interface:**
   ```bash
   docker exec zerolab-wg-easy wg show wg0
   ip link show wg0
   ```
4. Verify `net.ipv4.ip_forward = 1` via `sysctl net.ipv4.ip_forward`.

---

## 5. DNS Not Resolving Over VPN
**Symptoms:** WireGuard handshake succeeds (`RX/TX` increasing), HTTP by IP works, but domain names or `*.home.arpa` fail.

**Checks & Fixes:**
1. Confirm client WireGuard config sets `DNS = 172.28.10.10`.
2. Verify Pi-hole is listening on `ALL` inside its isolated container (`FTLCONF_dns_listeningMode=ALL`)—otherwise Pi-hole drops queries from `10.8.0.x` as "non-local":
   ```bash
   docker exec zerolab-pihole pihole-FTL --config dns.listeningMode
   ```
3. Verify UFW forwarding allows `wg0` (`DEFAULT_FORWARD_POLICY="DROP"` + explicit `ufw route allow in on wg0` and `out on wg0`):
   ```bash
   sudo ufw status verbose | grep -i wg0
   ```
4. Test the full chain from the host:
   ```bash
   dig @172.28.10.10 pihole.home.arpa
   dig @172.28.10.10 +dnssec cloudflare.com
   ```
