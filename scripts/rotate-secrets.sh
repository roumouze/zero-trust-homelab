#!/usr/bin/env bash
# ZeroLab Secret Generation & Rotation Helper
set -euo pipefail

VAULT_FILE="${1:-group_vars/vault.yml}"

if ! command -v openssl >/dev/null 2>&1; then
  echo "openssl is required." >&2
  exit 1
fi

if ! command -v ansible-vault >/dev/null 2>&1; then
  echo "ansible-vault is required." >&2
  exit 1
fi

echo "=== Fresh Cryptographically Random Passwords (256-bit) ==="
echo "vault_wg_easy_password:    $(openssl rand -base64 32 | tr -d '=+/' | cut -c1-32)"
echo "vault_pihole_password:     $(openssl rand -base64 32 | tr -d '=+/' | cut -c1-32)"
echo "vault_npm_admin_password:  $(openssl rand -base64 32 | tr -d '=+/' | cut -c1-32)"
echo "vault_restic_password:     $(openssl rand -base64 32 | tr -d '=+/' | cut -c1-32)"
echo ""

if [[ -f "${VAULT_FILE}" ]]; then
  echo "To update secrets in ${VAULT_FILE}:"
  echo "  1. ansible-vault edit ${VAULT_FILE}"
  echo "  2. (Optional) Rotate vault passphrase: ansible-vault rekey ${VAULT_FILE}"
  echo "  3. Re-deploy Pi-hole/env updates: ansible-playbook site.yml --tags stack,backup --ask-vault-pass"
  echo "  4. Note: wg-easy v15 & NPM store password hashes inside SQLite after first boot;"
  echo "     change their active login passwords in https://wg.home.arpa and https://npm.home.arpa UIs too."
else
  echo "Vault file '${VAULT_FILE}' not found. Initialize it with:"
  echo "  cp group_vars/vault.yml.example ${VAULT_FILE}"
  echo "  # Paste generated secrets above into ${VAULT_FILE}"
  echo "  ansible-vault encrypt ${VAULT_FILE}"
fi
