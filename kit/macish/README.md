# macish: a Mac-faithful Linux test harness
Cloud sandbox only (Ubuntu, root). FAKE DATA ONLY. What is real, what is not, and the test results are described below and in `replay/`.
- `setup.sh` builds everything under /opt/macish (bash 3.2.57 pinned by hash, Apple-source BSD commands, shims).
- `run-macish.sh [--ro-tmp] [--root] -- CMD` runs CMD with a Mac-looking /usr/bin, a case-insensitive /Users and user `tester`.
- `build/` compiles Apple's open-source command code (macOS 26.5 tags). `replay/` replays known Mac-only failures. `calibrate/` compares the harness with a real macOS run once minutes are available.
- Cloud-only (dataless) test files: set the attribute `user.macish.flags` to `0x40000020` on a file on the host side.
