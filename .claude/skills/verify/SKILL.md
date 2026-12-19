---
name: verify
description: Check LogiJuice edits before handoff and verify that a failed Swift test blocks the Stop hook.
---

Read docs/status/LAWS.md and docs/status/STATE.md first. Check the UTC time against the owner's measurement windows and wait out any hold.

Run these separately from the repository root. The script queues its own light job.

```sh
date -u
~/macq/macq status
scripts/check.sh
CLAUDE_STOP_CHECK_FILES=Tests/JuiceCLIKitTests/CLITests.swift scripts/check.sh
```

Expect exit 0 and confirm that JuiceCLIKitTests ran on the last command. A queue skip leaves verification pending.

For a failure control in a disposable checkout, add a test containing XCTFail() to CLITests. Repeat the last command and expect exit 1 with JuiceCLIKitTests in the failure list. Remove the temporary test and confirm the command passes again.

Report the targets, failures and skips. The full gate still requires all Swift tests, the app build and Vale. UI and hardware claims need separate checks in their real hosts.
