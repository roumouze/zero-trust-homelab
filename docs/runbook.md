# Operations Runbook

## 1. Initial Deployment (`bootstrap` -> `strict`)
1. Prepare `inventory.ini` and encrypted `group_vars/vault.yml`.
2. Run full deployment:
   ```bash
   make deploy
   ```
3. Add your first WireGuard peer using [scripts/add-client-howto.md](../scripts/add-client-howto.md) and connect the tunnel.
4. Confirm you can reach `https://pihole.home.arpa`, `https://wg.home.arpa`, `https://npm.home.arpa`, and `https://status.home.arpa`, and that `ssh -p 2222 zerolab@10.8.0.1` succeeds.
5. Lock down SSH exclusively to `wg0`:
   ```bash
   make deploy-strict
   ```
6. Update `inventory.ini` to `ansible_host=10.8.0.1 ansible_port=2222 ansible_user=zerolab` for future management over VPN.

---

## 2. Monitoring & Telegram/Discord Alerts

### Option A: Beszel (`monitoring_choice: beszel`, default)
1. Open `https://status.home.arpa` over VPN and create your admin account.
2. Click **Add System**, set Host/IP to `/beszel_socket/beszel.sock` (or click Copy Key), and copy the generated public SSH `KEY`.
3. Add `vault_beszel_agent_key: "<COPIED_KEY>"` to `group_vars/vault.yml` (`ansible-vault edit group_vars/vault.yml`) and re-run `make deploy`.
4. **Alerts:** In Beszel -> **Settings -> Notifications**, add a Shoutrrr URL:
   - **Telegram:** `telegram://<BOT_TOKEN>@telegram?chats=<CHAT_ID>`
   - **Discord:** `discord://<WEBHOOK_TOKEN>@<WEBHOOK_ID>`

### Option B: Uptime Kuma (`monitoring_choice: uptime_kuma`)
1. Deploy with `-e monitoring_choice=uptime_kuma`.
2. Open `https://status.home.arpa`, create monitors for `https://pihole.home.arpa`, `https://wg.home.arpa`, and `172.28.10.10:53` (DNS).
3. **Alerts:** In **Settings -> Notifications**, select **Telegram** or **Discord** and paste your bot token/chat ID or webhook URL.

### Backup Failure Alerts (Automatic)
When `backup_enabled: true` and `alert_provider` is `telegram` or `discord` (with `vault_alert_webhook_or_token` set), `zerolab-backup.sh` automatically dispatches an alert on any failed backup/prune/check run.

---

## 3. Backups & Restore (`backup_enabled: true`)
- **Check timer & logs:**
  ```bash
  sudo systemctl status zerolab-backup.timer
  sudo journalctl -u zerolab-backup.service -n 50 --no-pager
  ```
- **List snapshots:**
  ```bash
  sudo docker run --rm --env-file /etc/zerolab/restic.env -v /var/backups/zerolab-restic:/backup:ro restic/restic:0.19.1 snapshots
  ```
- **Restore `/opt/zerolab`:**
  ```bash
  sudo docker compose -f /opt/zerolab/docker-compose.yml down
  sudo docker run --rm --env-file /etc/zerolab/restic.env -v /var/backups/zerolab-restic:/backup:ro -v /opt/zerolab-restore:/restore restic/restic:0.19.1 restore latest --target /restore
  ```

---

## 4. Rotating Secrets & Updating Pinned Versions
- **Secrets:** Run `./scripts/rotate-secrets.sh` and follow the printed `ansible-vault` steps.
- **Image/Collection Updates:** Renovate opens PRs against `group_vars/all.yml` and `requirements.yml`, where CI runs Trivy + `ansible-lint`. Review changelogs, merge, then run `make deploy`.
