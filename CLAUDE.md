# betterPod project notes

betterPod is an iPod-style player for Anbernic handhelds running Knulli on the
Allwinner H700 (AArch64). The console player is in `rust/`. The separate
betterPod Share companion is in `mac/`.

## Rules

- Follow [DESIGN.md](DESIGN.md) for console UI and interactions. Preserve the
  established Go/iPod components and flows. Compare affected screens at 640×480
  against the archived Go reference and the native captures.
- Use English for code, comments, documentation and commits. Keep generated
  builds, test data and captures out of commits unless explicitly requested.
- Prioritize audio continuity. Measure the impact of new work in frame loops.
- Preserve user data and third-party notices. The migration reads the Go
  database in place and writes converted state only to the Rust database.
  Consult [the installation guide](README.md#upgrading-to-rust) before changing
  installation paths.

## Knulli build and release

- `rust/tools/build.sh test` runs the Rust test suite.
- `rust/tools/build.sh knulli` builds the AArch64 application and verifies its
  glibc requirement. `rust/tools/package.sh` builds `dist/betterpod-knulli.zip`.
- `python3 -m unittest discover -s tools -p 'test_gh_releases.py'` checks
  release tooling. To regenerate Go visual references, the parity tools
  extract the pinned source from Git history.
- Set the console release version in `rust/Cargo.toml` and `rust/Cargo.lock`.
  Add a `## v<version> (YYYY-MM-DD)` section to the root CHANGELOG. Store the
  verified package as `release/betterpod-v<version>-knulli.zip` and update
  `release/latest-knulli.json` or `release/beta-knulli.json` with its version,
  application (`betterpod`), architecture (`aarch64-linux`), path, URL, size,
  SHA-256 and notes.
- Use a release commit beginning `v<version>:`. The Releases workflow
  publishes after the change reaches main. Stable releases become Latest.
  Historical release assets and the KnulliPod bridge remain available.

## Console runtime

- Knulli starts `betterPod.sh` from Ports. The launcher starts
  `betterpod/betterpod` with Knulli's controller mappings and SDL2. The
  application uses the bundled SDL_mixer and PipeWire for playback.
- Music normally lives in `/userdata/music`. New private state lives in
  `betterpod/rust-conf`, or reuses the earlier preview's
  `betterpod-rust/conf`. Settings → Database can move the active database.
- The launcher parks EmulationStation audio before playback, restores it on
  exit, and cleans up its own battery saver pause marker and display state.
  While music, Listen or video runs, the marker prevents the Knulli idle
  watcher from muting or suspending playback.
- Logs are in `betterpod/betterpod-rust.log` and the three previous sessions.
  For Bluetooth silence, check the selected sink's mute, current PipeWire
  error deltas and the idle marker before changing codec or reconnecting.

See [the player reference](rust/README.md) for runtime options, filesystem
and update safety, audio and rendering details, and validation.
