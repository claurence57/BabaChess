# Release notes — 1.x line

One file per published version of the **1.x** line, named
`RELEASE_NOTES_<version>.md`, exactly as `CHANGELOG.md`, `DEVELOPMENT.md` and
the documentation refer to it.

The 1.x line is frozen at the `v1.x-final` tag; it still receives correctness
and portability fixes, and a fix release gets its notes here.

The release tooling finds the file by the **major** number of the version it is
cutting: `1.6.2` → `release_notes-1.x/RELEASE_NOTES_1.6.2.md`. Notes for the
2.x line live in `release_notes-2.x/`.

Inside a published archive the file is copied to the archive **root** as
`RELEASE_NOTES_<version>.md`, so a user who unpacks it finds the notes next to
the binary, not in a subdirectory whose name depends on the branch.
