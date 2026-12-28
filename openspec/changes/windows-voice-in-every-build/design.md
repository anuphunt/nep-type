# Design

## Decisions

**The Mac's build value, not a switch.** `NEPTYPE_VOICE` already means this in the Mac scripts,
so one word decides on both. Unset means yes. A misspelt value stops the build instead of
quietly choosing. When the voice files are missing the build fails: falling back to an
installer without voice typing would release the wrong thing unnoticed.

**One file name.** The two kinds are never released side by side, and the update feed and the
website expect `-setup.exe`. `package.json` says which kind a file is.

**Test the installer that people get.** `verify.ps1` runs on the ordinary package, now with
voice typing, together with its upgrade and rollback fixtures. The second job downloads that
same package instead of building another, and compares what it installs with the hashes in
`package.json`. It builds only one more installer, without voice typing, on a machine that has
the voice files, and installs it over the ordinary one and the ordinary one over it. That
covers an update from a version without voice typing.

**Two setup helpers stay.** A setup helper installs only the exact files it was built with. A
build that has the voice files makes one for each kind, and `package.ps1` picks the right one.
`verify.ps1` takes the helper from the package it checks.

**A release without voice typing stays possible.** The workflow has a choice when started by
hand. It then builds and fully checks that kind, and skips the voice job.

## Risks

- Nobody has tried voice typing on a real PC. It is Beta, records nothing until the person
  agrees, can be switched off, and a later version can be built without it.
- The programs are unsigned, and one more unsigned program may trouble antivirus software.
  That is unknown until people use it.
