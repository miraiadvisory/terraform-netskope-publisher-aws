#!/bin/bash
# First step of the SSM registration document: boot the new publisher on the
# current linux-aws kernel before it registers (INFRA-1890).
#
# The Netskope AMI boots an old kernel; unattended-upgrades installs newer ones,
# but they only take effect after a reboot that nobody does. This step installs
# linux-aws and, if a reboot is required, exits 194: SSM reboots the instance and
# runs this step again. On that second pass nothing is pending, so it removes the
# kernels that are not running and the document goes on to register the publisher.
#
# Guards:
# - Only on a fresh instance (uptime under MAX_UPTIME_SECONDS). If this step ever
#   runs again on publishers already serving traffic, none of them reboots: three
#   publishers rebooting together would take NPA down.
# - At most MAX_REBOOTS reboots per instance, so a kernel installed during the
#   reboot cannot loop it.
# - It never fails: an error is logged and the step exits 0, so registration
#   still runs (a publisher on an old kernel beats no publisher).
#
# Overridable for the tests (tests/patch-kernel.test.sh): UPTIME_FILE,
# REBOOT_REQUIRED_FILE, STATE_DIR, and the commands on PATH.
set -u

MAX_UPTIME_SECONDS="${MAX_UPTIME_SECONDS:-1800}"
MAX_REBOOTS="${MAX_REBOOTS:-2}"
UPTIME_FILE="${UPTIME_FILE:-/proc/uptime}"
REBOOT_REQUIRED_FILE="${REBOOT_REQUIRED_FILE:-/var/run/reboot-required}"
STATE_DIR="${STATE_DIR:-/var/lib/npa-patch-kernel}"
export DEBIAN_FRONTEND=noninteractive
APT="apt-get -q -y -o DPkg::Lock::Timeout=900"

log() { echo "patch-kernel: $*"; }
done_ok() { log "$*"; exit 0; }

uptime_s=$(cut -d. -f1 "$UPTIME_FILE" 2>/dev/null || echo 0)
if [ "$uptime_s" -gt "$MAX_UPTIME_SECONDS" ]; then
  done_ok "up ${uptime_s}s, not a fresh instance: kernel left as is, no reboot"
fi

mkdir -p "$STATE_DIR" || done_ok "cannot create $STATE_DIR, skipping"
reboots=$(cat "$STATE_DIR/reboots" 2>/dev/null || echo 0)

$APT update >/dev/null || done_ok "apt-get update failed, skipping"
$APT install linux-aws >/dev/null || done_ok "installing linux-aws failed, skipping"

if [ -f "$REBOOT_REQUIRED_FILE" ]; then
  if [ "$reboots" -ge "$MAX_REBOOTS" ]; then
    done_ok "reboot still required after ${reboots} reboots: going on without it"
  fi
  echo $((reboots + 1)) >"$STATE_DIR/reboots"
  log "running $(uname -r), reboot required: rebooting (exit 194)"
  exit 194
fi

# Nothing pending: remove every versioned kernel package that is not the running
# one. The patterns only match versioned packages (linux-image-6.8.0-1069-aws,
# linux-aws-6.5-headers-6.5.0-1024), never others like linux-headers-3.0. The
# version without the -aws suffix also matches linux-aws-6.8-headers-<version>.
running=$(uname -r)
version=${running%-aws}
old=""
for p in $(dpkg-query -W -f='${Package}\n' 'linux-image-[0-9]*-aws' 'linux-modules-[0-9]*-aws' \
  'linux-headers-[0-9]*-aws' 'linux-aws-[0-9]*-headers-[0-9]*' 2>/dev/null); do
  case $p in
    *"$version"*) ;;
    *) old="$old $p" ;;
  esac
done
if [ -n "$old" ]; then
  # shellcheck disable=SC2086
  $APT purge $old >/dev/null || done_ok "purging old kernels failed:$old"
  log "purged:$old"
fi
done_ok "running $running"
