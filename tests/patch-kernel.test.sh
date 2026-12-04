#!/bin/bash
# Tests for scripts/patch-kernel.sh with stub apt-get, dpkg-query and uname.
#   bash tests/patch-kernel.test.sh
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
script="$here/scripts/patch-kernel.sh"
fails=0

setup() {
  work=$(mktemp -d)
  mkdir -p "$work/bin"
  : >"$work/apt.log"
  cat >"$work/bin/apt-get" <<EOF
#!/bin/sh
echo "\$*" >>"$work/apt.log"
exit \${APT_EXIT:-0}
EOF
  cat >"$work/bin/uname" <<'EOF'
#!/bin/sh
echo "${RUNNING:-6.8.0-1070-aws}"
EOF
  # Like dpkg-query -W: prints the installed packages matching any of the globs.
  cat >"$work/bin/dpkg-query" <<'EOF'
#!/bin/bash
shift 2
for p in ${INSTALLED:-}; do
  for g in "$@"; do
    # shellcheck disable=SC2053
    if [[ $p == $g ]]; then echo "$p"; break; fi
  done
done
EOF
  chmod +x "$work/bin/"*
  export PATH="$work/bin:/usr/bin:/bin"
  export UPTIME_FILE="$work/uptime" REBOOT_REQUIRED_FILE="$work/reboot-required" STATE_DIR="$work/state"
  echo "120.55 200.00" >"$UPTIME_FILE"
  unset APT_EXIT RUNNING INSTALLED
}

run() { out=$(bash "$script" 2>&1); code=$?; }

check() { # description, condition
  if eval "$2"; then echo "ok   $1"; else echo "FAIL $1 (exit $code, out: $out)"; fails=$((fails + 1)); fi
}

setup
echo "2000000.10 1.0" >"$UPTIME_FILE"
touch "$REBOOT_REQUIRED_FILE"
run
check "running publisher: no apt, no reboot" '[ $code -eq 0 ] && [ ! -s "$work/apt.log" ]'

setup
touch "$REBOOT_REQUIRED_FILE"
run
check "fresh instance with reboot required: installs linux-aws and exits 194" \
  '[ $code -eq 194 ] && grep -q "install linux-aws" "$work/apt.log" && [ "$(cat "$STATE_DIR/reboots")" = 1 ]'

setup
touch "$REBOOT_REQUIRED_FILE"
mkdir -p "$STATE_DIR" && echo 2 >"$STATE_DIR/reboots"
run
check "reboot cap reached: goes on with exit 0" '[ $code -eq 0 ] && echo "$out" | grep -q "going on without it"'

setup
export RUNNING=6.8.0-1070-aws INSTALLED="linux-image-6.5.0-1024-aws linux-image-6.8.0-1069-aws linux-image-6.8.0-1070-aws linux-modules-6.8.0-1069-aws linux-headers-6.8.0-1070-aws linux-aws-6.8-headers-6.8.0-1070 linux-aws-6.5-headers-6.5.0-1024 linux-headers-3.0 linux-image-aws linux-headers-aws"
run
purge=$(grep '^-q -y -o DPkg::Lock::Timeout=900 purge' "$work/apt.log")
check "after the reboot: purges old kernels" \
  '[ $code -eq 0 ] && echo "$purge" | grep -q "linux-image-6.5.0-1024-aws" && echo "$purge" | grep -q "linux-image-6.8.0-1069-aws" && echo "$purge" | grep -q "linux-aws-6.5-headers-6.5.0-1024"'
check "after the reboot: keeps every package of the running kernel" \
  '! echo "$purge" | grep -q "1070"'
check "after the reboot: leaves non-kernel and meta packages alone" \
  '! echo "$purge" | grep -qE "linux-headers-3\.0|linux-image-aws|linux-headers-aws"'

setup
export APT_EXIT=100
touch "$REBOOT_REQUIRED_FILE"
run
check "apt failure: exit 0 so registration still runs" '[ $code -eq 0 ] && [ ! -f "$STATE_DIR/reboots" ]'

[ $fails -eq 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
