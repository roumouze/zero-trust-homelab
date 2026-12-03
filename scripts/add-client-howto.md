# Adding a WireGuard Client & Trusting Internal TLS

## 1. Access the `wg-easy` v15 Admin UI Safely
Because `wg-easy` binds exclusively to the internal `proxy_net` bridge (`172.28.20.1:51821`) and is proxied only inside the VPN, use a **one-time SSH port-forward** from your workstation to provision your very first client:

```bash
ssh -N -L 51821:172.28.20.1:51821 -p 2222 zerolab@<SERVER_PUBLIC_IP>
```

Open `http://127.0.0.1:51821` in your browser and sign in with `wg_easy_admin_user` (default `admin`) and `vault_wg_easy_password`.

> Once your first VPN client is connected, close the SSH tunnel—from then on, access `wg-easy` directly over HTTPS at `https://wg.home.arpa`!

## 2. Create and Import a Client Profile
1. Click **New Client** (e.g., `laptop-work` or `phone`).
2. Download the `.conf` file (desktop) or scan the **QR Code** (mobile WireGuard app).
3. Verify the generated client config includes:
   - `Endpoint = <PUBLIC_IP>:51820`
   - `DNS = 172.28.10.10` (Pi-hole)
   - `AllowedIPs = 0.0.0.0/0, ::/0` (full tunnel)
4. Activate the WireGuard tunnel.

## 3. Trust the Internal Root CA (`tls_mode: internal_ca`)
Copy `/opt/zerolab/certs/zerolab-ca.crt` to your workstation once:

```bash
scp -P 2222 zerolab@<SERVER_PUBLIC_IP>:/opt/zerolab/certs/zerolab-ca.crt ./zerolab-ca.crt
```

Install it into your OS/browser trust store:
- **Ubuntu/Debian:** `sudo cp zerolab-ca.crt /usr/local/share/ca-certificates/ && sudo update-ca-certificates`
- **macOS:** `sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain zerolab-ca.crt`
- **Windows (PowerShell Admin):** `Import-Certificate -FilePath .\zerolab-ca.crt -CertStoreLocation Cert:\LocalMachine\Root`
- **iOS / Android:** Import `zerolab-ca.crt` via Settings -> Security / VPN & Device Management -> Install CA Certificate.

## 4. Optional: Lock Down SSH to `strict` Mode
After confirming VPN + SSH (`ssh -p 2222 zerolab@10.8.0.1`) works over WireGuard:

```bash
ansible-playbook site.yml --tags hardening,verify -e ssh_mode=strict --ask-vault-pass
```
