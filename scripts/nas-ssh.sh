#!/bin/sh
# Drop-in for `sshpass -e ssh ...`: ssh with the password from $SSHPASS.
#
# sshpass types the password into a pseudo-terminal. On macOS ssh sometimes
# can't open it ("read_passphrase: can't open /dev/tty: Device not configured"),
# sends an empty password and fails with an intermittent
# "Permission denied (publickey,password)". Here ssh gets the password from
# this same script run as SSH_ASKPASS, so no terminal is involved
# (SSH_ASKPASS_REQUIRE needs OpenSSH 8.4+).
if [ -n "${NAS_SSH_ASKPASS_MODE:-}" ]; then
  printf '%s\n' "$SSHPASS"
  exit 0
fi
: "${SSHPASS:?export SSHPASS}"
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
NAS_SSH_ASKPASS_MODE=1 SSH_ASKPASS="$SELF" SSH_ASKPASS_REQUIRE=force exec ssh "$@"
