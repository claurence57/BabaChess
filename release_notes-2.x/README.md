# Release notes — 2.x line

One file per published version of the **2.x** line, named
`RELEASE_NOTES_<version>.md`:

    release_notes-2.x/RELEASE_NOTES_2.0.0.md

This directory is empty on purpose: no 2.x version has been released yet. The
2.x line is the active development branch (`babachess-2.x`), and the first
release cut from it will be 2.0.0.

The release tooling finds the file by the **major** number of the version it is
cutting (`2.0.0` → `release_notes-2.x/RELEASE_NOTES_2.0.0.md`), and refuses to
publish a tag whose notes are missing rather than creating a release with an
empty body. Notes for the frozen 1.x line live in `release_notes-1.x/`.
