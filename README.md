# macish: a Mac-like Linux test harness (fake data only)
This repo holds a test harness and nothing else: no personal scripts, no personal data. Every file is generic or made up.

- `kit/macish/` is the harness. See its README. It runs in a Linux sandbox only.
- `.github/workflows/calibrate.yml` starts by hand (workflow_dispatch). It runs one fixed list of read-only commands on a real macOS runner so the harness output can be compared with the real thing.

"Passed in the harness" is NOT the same as "tested on a Mac". The harness copies a lot of Mac behavior, and does not copy Seatbelt, real cloud-only files, TCC prompts or launchd.
