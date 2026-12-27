# BrimKit

An all-in-one music practice app for Android, built with Kotlin, Jetpack Compose, Material 3 and Dynamic Colours.

## Features

- Practice tracker, stopwatch, countdown timer and calendar scheduling
- Multi-track metronome with swipe gestures
- Instrument tuner
- Voice recorder and music player
- Chat-style notes
- Score maker and piano-sound player with ♭ ♮ ♯

Requires Android 10 or later. Dynamic Colours need Android 12 or later.

## Build

GitHub Actions (`.github/workflows/build.yml`) builds both APKs. Locally, with JDK 17, Gradle 8.9 and the Android SDK:

    gradle assembleRelease assembleDebug

| Build | Label | Package name |
|---|---|---|
| Release | BrimKit | org.danielpow.brimkit |
| Debug | BrimKit (Debug) | org.danielpow.brimkit.debug |

Both APKs are **unsigned**. The APKs from Releases are signed locally by the developer.

## License

Copyright (C) 2026 Daniel-Pow

This project is licensed under the GNU Affero General Public License, version 3 or (at your option) any later version (`AGPL-3.0-or-later`). It comes without any warranty. See [LICENSE](LICENSE).


#Development & Credits

This application was designed and specified by Daniel Pow, and developed with the help of Claude by Anthropic.
The app icon was generated using ChatGPT (by OpenAI).
This project is owned and maintained by Daniel Pow, and is 100% Free and Open Source Software (FOSS) licensed under AGPL-3.0-or-later (No Ads, No In-App Purchases).
