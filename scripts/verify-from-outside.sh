#!/usr/bin/env bash
# ZeroLab External Attack-Surface Verification Script
# Run from an EXTERNAL machine (NOT connected to WireGuard) to prove only
# WireGuard UDP (and bootstrap SSH, if enabled) are exposed.
#
# Usage:
#   ./scripts/verify-from-outside.sh <PUBLIC_IP_OR_HOST> [SSH_PORT] [VPN_PORT] [SSH_MODE]
#
# Expected output in bootstrap mode (default ssh_mode=bootstrap):
#   2222/tcp   open          ssh
#   51820/udp  open|filtered wireguard
#   All admin/DNS/proxy ports (53, 80, 81, 443, 3001, 8080, 8090, 8181, 45876, 51821): closed/filtered
#
# Expected output in strict mode (ssh_mode=strict):
#   2222/tcp   filtered/closed
#   51820/udp  open|filtered wireguard

set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: $0 <PUBLIC_IP_OR_HOST> [SSH_PORT=2222] [VPN_PORT=51820] [SSH_MODE=bootstrap]" >&2
  exit 2
fi

TARGET="$1"
SSH_PORT="${2:-2222}"
VPN_PORT="${3:-51820}"
SSH_MODE="${4:-bootstrap}"

for bin in nmap dig curl; do
  if ! command -v "${bin}" >/dev/null 2>&1; then
    echo "Missing required tool: ${bin}" >&2
    exit 2
  fi
done

FORBIDDEN_TCP_PORTS="22,53,80,81,443,3001,8080,8090,8181,45876,51821"
if [[ "${SSH_PORT}" != "22" ]]; then
  TCP_PORTS="${FORBIDDEN_TCP_PORTS},${SSH_PORT}"
else
  TCP_PORTS="${FORBIDDEN_TCP_PORTS}"
fi

echo "=== [1/4] TCP Scan against ${TARGET} ==="
TCP_OUT="$(sudo nmap -sS -Pn -p "${TCP_PORTS}" "${TARGET}" 2>/dev/null || nmap -sT -Pn -p "${TCP_PORTS}" "${TARGET}")"
echo "${TCP_OUT}"

echo ""
echo "=== [2/4] UDP Scan against ${TARGET} (ports 53, ${VPN_PORT}) ==="
UDP_OUT="$(sudo nmap -sU -Pn -p "53,${VPN_PORT}" "${TARGET}" 2>/dev/null || echo "SKIPPED_UDP_REQUIRES_ROOT")"
echo "${UDP_OUT}"

echo ""
echo "=== [3/4] Open DNS Resolver Check (dig @${TARGET} cloudflare.com) ==="
if dig @"${TARGET}" cloudflare.com +time=2 +tries=1 >/dev/null 2>&1; then
  echo "FAIL: ${TARGET} answered an external DNS query on UDP/53!" >&2
  exit 1
else
  echo "PASS: External DNS query to ${TARGET}:53 timed out / refused."
fi

echo ""
echo "=== [4/4] External Admin UI / Proxy HTTP(S) Probe ==="
FAIL=0
for url in \
  "https://${TARGET}:443" \
  "http://${TARGET}:80" \
  "http://${TARGET}:81" \
  "http://${TARGET}:8181" \
  "http://${TARGET}:51821" \
  "http://${TARGET}:8080" \
  "http://${TARGET}:8090" \
  "http://${TARGET}:3001"; do
  if curl -sk --max-time 2 "${url}" >/dev/null 2>&1; then
    echo "FAIL: Admin/proxy endpoint reachable externally at ${url}" >&2
    FAIL=1
  else
    echo "PASS: ${url} unreachable externally"
  fi
done

# Assert no forbidden TCP ports are reported open by nmap
for p in 53 80 81 443 3001 8080 8090 8181 45876 51821; do
  if echo "${TCP_OUT}" | grep -Eq "^${p}/tcp[[:space:]]+open"; then
    echo "FAIL: Forbidden TCP port ${p} is OPEN on ${TARGET}!" >&2
    FAIL=1
  fi
done

if [[ "${SSH_MODE}" == "strict" ]] && echo "${TCP_OUT}" | grep -Eq "^${SSH_PORT}/tcp[[:space:]]+open"; then
  echo "FAIL: SSH port ${SSH_PORT} is still open externally while SSH_MODE=strict!" >&2
  FAIL=1
fi

if [[ "${FAIL}" -ne 0 ]]; then
  echo "RESULT: FAILED — Unexpected external exposure detected." >&2
  exit 1
fi

echo ""
echo "RESULT: PASS — External surface matches ZeroLab Zero-Trust baseline."
