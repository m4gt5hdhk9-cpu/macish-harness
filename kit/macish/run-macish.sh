#!/bin/bash
# run-macish.sh [--root] [--no-ci] [--ro-tmp] -- COMMAND [ARGS...]
# Runs COMMAND in a private mount namespace where /usr/bin and /bin are the macOS-lookalike tree built by setup.sh,
# /Users is a case-insensitive, case-preserving folder (ciopfs), and the user is "tester" (uid 501, group staff 20).
# Nothing outside the namespace changes. Needs root (cloud sandbox).
M=${MACISH_HOME:-/opt/macish}
ROOT=0; CI=1; ROTMP=0
while [ $# -gt 0 ]; do case "$1" in --root) ROOT=1; shift;; --no-ci) CI=0; shift;; --ro-tmp) ROTMP=1; shift;; --) shift; break;; *) break;; esac; done
[ $# -gt 0 ] || { echo "usage: run-macish.sh [--root] [--no-ci] -- command args"; exit 2; }
[ -d "$M/root/usr/bin" ] || { echo "STOPPED: run setup.sh first"; exit 1; }
export MACISH_M=$M MACISH_ROOT=$ROOT MACISH_CI=$CI MACISH_ROTMP=$ROTMP
exec unshare -m --propagation private bash -c '
  set -e
  mkdir -p /Users
  BACK=$MACISH_M/ci-backing; mkdir -p "$BACK"
  if [ "$MACISH_CI" = 1 ]; then
    ciopfs -f -o allow_other,nonempty "$BACK" /Users >/dev/null 2>&1 </dev/null &
    CP=$!
    n=0; while ! grep -q " /Users .* - fuse" /proc/self/mountinfo && [ $n -lt 100 ]; do sleep 0.1; n=$((n+1)); done
    grep -q " /Users .* - fuse" /proc/self/mountinfo || { echo "STOPPED: ciopfs did not mount" >&2; kill $CP; exit 1; }
    [ -d /Users/tester ] || { mkdir -p /Users/tester; chown 501:20 /Users/tester; }
  else
    mount --bind $MACISH_M/Users /Users; chown 501:20 /Users/tester
  fi
  mount --bind $MACISH_M/etc/passwd /etc/passwd; mount --bind $MACISH_M/etc/group /etc/group
  [ "$MACISH_ROTMP" = 1 ] && mount -t tmpfs -o ro,size=1m none /tmp
  # the host tools used below are copied to $MACISH_M/sys, because /usr/bin is hidden from here on
  mount --bind $MACISH_M/root/usr/bin /usr/bin
  export MACISH_GNU=$MACISH_M/gnu
  if [ "$MACISH_ROOT" = 1 ]; then U="" ; HOMEDIR=/var/root; mkdir -p /var/root; else U="$MACISH_M/sys/setpriv --reuid=501 --regid=20 --clear-groups"; HOMEDIR=/Users/tester; fi
  $U $MACISH_M/sys/env -i HOME=$HOMEDIR USER=tester LOGNAME=tester SHELL=/bin/zsh LANG=en_US.UTF-8 \
       PATH=/usr/bin:/bin:/usr/sbin:/sbin BASH_ENV=$MACISH_M/etc/bashenv MACISH_GNU=$MACISH_M/gnu TERM=xterm-256color TMPDIR=/tmp \
       "$@"
  rc=$?
  [ -n "${CP:-}" ] && kill $CP 2>/dev/null
  exit $rc
' macish-ns "$@"
