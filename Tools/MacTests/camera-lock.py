#!/usr/bin/env python3
# File: Tools/MacTests/camera-lock.py
# Description: Serialize Bonjour test cameras across worktrees. Only the running camera holds the lock.
# Author: Libor Ballaty <liborballaty@gmail.com>, with GPT-6 (iphonescope worker-72014b)
# Created: 2026-12-27

import fcntl
import os
import stat
import sys
import time
import uuid

LOCK = "/tmp/justscope-mac-test-camera.lock"
TIMEOUT = 300


def owner(fd):
    # The PID is diagnostic only. Never unlink the inode on a stale PID: two waiters could split the lock.
    raw = os.pread(fd, 24, 0).strip()
    if not raw.isdigit() or not 0 < int(raw) <= 2147483647:
        return "owner starting"
    pid = int(raw)
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return f"stale PID {pid}"
    except PermissionError:
        pass  # A live process owned by a different user.
    return f"live PID {pid}"


def main():
    # Keep one inode across users and checkouts. Never follow links or truncate another file.
    old_mask = os.umask(0)
    try:
        fd = os.open(LOCK, os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW | os.O_NONBLOCK, 0o666)
    finally:
        os.umask(old_mask)
    info = os.fstat(fd)
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1:
        sys.exit(f"Unsafe test camera lock: {LOCK}")
    start = time.monotonic()
    report_at = start
    while True:
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            break
        except BlockingIOError:
            now = time.monotonic()
            if now - start >= TIMEOUT:
                sys.exit(f"Test camera timeout after {TIMEOUT}s: {owner(fd)}")
            if now >= report_at:
                print(f"Test camera waiting: {owner(fd)}, {now - start:.1f}s elapsed", file=sys.stderr, flush=True)
                report_at = now + 15
            time.sleep(0.25)

    os.ftruncate(fd, 0)
    os.write(fd, f"{os.getpid()}\n".encode())
    # DNS-SD permits 15 characters before ._tcp including the underscore. Both peers share this process.
    service = "_js" + uuid.uuid4().hex[:12] + "._tcp"
    print(f"Test camera acquired: PID {os.getpid()}, waited {time.monotonic() - start:.2f}s, {service}",
          file=sys.stderr, flush=True)
    os.environ["JUSTSCOPE_LOOPBACK_TYPE"] = service
    # exec preserves the owner PID. The kernel releases the lock even after a crash or SIGKILL.
    os.set_inheritable(fd, True)
    os.execv(sys.argv[1], sys.argv[1:])


if __name__ == "__main__":
    main()
