# Distribution

## Build a Friend Release

Prerequisites on the build Mac:

```bash
brew install cmake ripgrep create-dmg
```

The build also needs Xcode 26 (macOS 26 SDK) because the Apple engine and the
clean-up step use the `Speech` and `FoundationModels` frameworks of macOS 26.
The resulting app still runs on macOS 14 and 15 with the Parakeet, Whisper
and Cohere engines.

`scripts/build-app.sh` builds `whisper-cli` and `parakeet-cli` from the
pinned whisper.cpp source (version and SHA-256 in the script): statically,
with Metal embedded and without OpenMP, for macOS 14. Homebrew's whisper.cpp
bottles target only the newest macOS (minimum macOS 26) and would not start
on macOS 14 or 15. The build stops if any bundled binary requires a newer
macOS than 14.0 or links anything from Homebrew. The first build takes about
30 seconds longer; later builds reuse `build/vendor`.

It also downloads the CrispASR runtime for Cohere
(`crispasr-macos-arm64.tar.gz`, version and SHA-256 pinned in the script)
into `build/vendor` and stops if the checksum differs.

Create the checked DMG:

```bash
./scripts/build-dmg.sh
```

Artifacts:

```text
dist/Local-Flow-VERSION.dmg
dist/Local-Flow-VERSION.dmg.sha256
```

The DMG contains:

- the portable `Local Flow.app`
- a link to the macOS Applications folder
- a compact visual drag-to-Applications installation layout
- a written four-step guide for manual first-launch approval
- bundled, statically linked `whisper-cli` and `parakeet-cli`, the CrispASR
  runtime (`crispasr`, `libc2pa_c.dylib`) and third-party
  notices
- the Local Flow app icon

It does not contain speech models, recordings, settings or credentials.

## Publish a GitHub Release

1. Update `VERSION`.
2. Update `CURRENT-STATE.md` when architecture or release behavior changed.
3. Run:

```bash
./scripts/build-dmg.sh
```

4. Commit and tag the release:

```bash
git add .
git commit -m "Release VERSION"
git tag "vVERSION"
git push origin main --tags
```

5. Upload the DMG:

```bash
gh release create "vVERSION" \
  "dist/Local-Flow-VERSION.dmg" \
  "dist/Local-Flow-VERSION.dmg.sha256" \
  --title "Local Flow VERSION" \
  --notes "Friend release for Apple Silicon Macs running macOS 14 or newer."
```

## Recipient Update Process

1. Download the newest DMG from GitHub Releases.
2. Open it.
3. Drag Local Flow into `Programme`.
4. Choose `Replace`.

Downloaded models, selected settings, dictionary and transcript history remain
in the user's Library and are not removed by replacing the app.

Local Flow checks the latest GitHub release on startup. If a newer semantic
version exists, the settings window and menu-bar menu link to that release.
Installation still uses the explicit DMG replacement flow; the app does not
silently replace itself.

## Gatekeeper

The current friend builds are ad-hoc signed but not Apple-notarized. On first
launch, a recipient may need:

1. right-click `Local Flow`
2. choose `Open`
3. confirm `Open`

For normal double-click installation without this warning, use an Apple
Developer ID certificate and notarize the DMG.
