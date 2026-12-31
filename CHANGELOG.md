# Changelog

## [2.0.2] - 2026-12-31

### Added
-To save audio files and scores on your local storage.
### Changed
-Improved the score maker, allow more lines of score, available to manage it in your local storage.
-Allow you to save your audio files in your local storage.

## [2.0.1] - 2026-12-31

### Added
- Practice calendar for planning practice and recording completed sessions.
- Full backup export and import, including app data and audio recordings.
- Audio import, playlists, renaming, deletion, and persistent playback controls.
- MusicXML import for scores.
- Tap tempo, metronome meter, accent, and volume controls.

### Changed
- Replaced the practice scheduling dialog with the practice calendar.

## [2.0.0] (versionCode 2) - 2026-12-29

### Changed
- Rewritten in Flutter (previously Kotlin and Jetpack Compose).
- Emoji tab icons replaced with Material icons.
- One workflow now builds unsigned release and debug APK, DMG, RPM and EXE.

### Added
- macOS, Linux (RPM) and Windows builds.
- Third-party sources list (including Android Jetpack) and licenses page in About.
- On desktop, practice scheduling opens an `.ics` calendar file.

### Breaking
- Data from 1.x (notes, score, practice log, settings, recordings) is not migrated. Back up anything you need before replacing 1.x.
