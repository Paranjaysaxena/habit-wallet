<div align="center">

# 🪙 Habit Wallet

**A habit tracker that pays you (in virtual cash) for showing up.**

Do a habit, earn cash. Skip it, lose cash. Spend it on real-life treats and see where it went.

[![Latest release](https://img.shields.io/github/v/release/Paranjaysaxena/habit-wallet?label=download&color=7C5CFF)](https://github.com/Paranjaysaxena/habit-wallet/releases/latest)
[![Build](https://github.com/Paranjaysaxena/habit-wallet/actions/workflows/build-apk.yml/badge.svg)](https://github.com/Paranjaysaxena/habit-wallet/actions/workflows/build-apk.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-00A888)](LICENSE)
![Platform: Android](https://img.shields.io/badge/platform-Android-3DDC84?logo=android&logoColor=white)
![Built with Flutter](https://img.shields.io/badge/built%20with-Flutter-02569B?logo=flutter&logoColor=white)

<img src="docs/screenshots/today.png" width="200" alt="Today screen with habits, progress ring and wallet balance">&nbsp;
<img src="docs/screenshots/detail.png" width="200" alt="Habit detail with streaks, stats and calendar">&nbsp;
<img src="docs/screenshots/stats.png" width="200" alt="Statistics with completion rate and daily chart">&nbsp;
<img src="docs/screenshots/insights.png" width="200" alt="Wallet insights showing spending by category">

</div>

## Why Habit Wallet?

Streaks are motivating until you break one. Habit Wallet adds a second reason to keep going: every habit is worth an amount of **virtual cash** that you choose.

- ✅ **Done** on a scheduled day → the amount is **added** to your wallet
- ❌ **Missed** → the amount is **taken away** (optional per habit)
- 🛍️ **Treat yourself** → log a real-life purchase as a *spend* and it comes out of your wallet, so you can see whether your discipline "paid" for it

All money is pretend. The app never connects to a bank, a payment service or any server. Your data stays on your phone.

## Features

### 📋 Habits
- Emoji icon and colour for every habit, so they're easy to spot
- Schedule every day or on chosen weekdays (Weekdays, Weekends and Mon·Wed·Fri shortcuts)
- Optional daily reminder per habit
- Start dates in the past (to fill in history) or the future
- Tick off past days from the week strip or the habit's calendar; the wallet recalculates
- 🤒 **Sick days**: excuse a day so misses don't cost cash or break streaks
- Archive, restore, reorder and delete

### 💰 Wallet
- Running balance that carries over month to month (it can go negative)
- Activity history filtered by earned, missed and spends
- Spends with category, note and date; custom categories with emojis
- Insights: spending by category, biggest spends, balance trend and monthly cash flow
- Choose a currency in Settings: ₹, $, €, £, ¥ and more, or Coins / Points

### 📊 Analytics
- Daily progress ring with cash earned and still to earn
- Per habit: current and best streak, completion rate, cash earned and lost, month calendar, 12-week chart and consistency heatmap
- Overall for 7 days, 30 days, 90 days or all time: completion rate, check-ins, perfect days, best weekdays and a habit leaderboard

### 🎨 Look and feel
- Clean dark and light themes that follow your phone (or pick one in Settings)
- Everything is one or two taps away

### 🔒 Your data
- Stored on the phone, with safe writes and a backup of the previous version
- Export or import a backup file whenever you like
- Optional automatic Google Drive backup (off by default, see [below](#optional-google-drive-backup))

## Screenshots

| Today | Habit | Stats | Wallet | New habit |
|:---:|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/today.png" width="160" alt="Today"> | <img src="docs/screenshots/detail.png" width="160" alt="Habit detail"> | <img src="docs/screenshots/stats.png" width="160" alt="Statistics"> | <img src="docs/screenshots/wallet.png" width="160" alt="Wallet activity"> | <img src="docs/screenshots/editor.png" width="160" alt="New habit editor"> |

**Light theme**

| Today | Stats | Wallet | Insights |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/light-today.png" width="160" alt="Today, light theme"> | <img src="docs/screenshots/light-stats.png" width="160" alt="Statistics, light theme"> | <img src="docs/screenshots/light-wallet.png" width="160" alt="Wallet, light theme"> | <img src="docs/screenshots/light-insights.png" width="160" alt="Insights, light theme"> |

## Download

1. On your Android phone, open the [latest release](https://github.com/Paranjaysaxena/habit-wallet/releases/latest).
2. Download `HabitWallet-….apk` and open it.
3. If Android asks, allow your browser or Files app to install unknown apps.

New versions install over the old one and keep your data. Requires Android 7.0 or newer.

## How the wallet works

| Situation | Effect on balance |
|---|---|
| Habit done on a scheduled day | **+ amount** (credited as soon as you tick it) |
| Habit not done on a scheduled day, once the day is over | **− amount** |
| Today, not done yet | Pending: nothing happens until midnight |
| "Deduct cash if missed" is off for the habit | Missing costs nothing |
| Sick day | Misses cost nothing; streaks are kept |
| Unscheduled days, days before the start date, archived habits | Never count |
| A spend | **− amount** |

- Changing a habit's amount or days applies from today. Turn on "Also apply to past days" to recalculate history.
- Balance = starting balance + credits − deductions − spends. It never resets.

## Build from source

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer and the Android SDK.

```bash
git clone https://github.com/Paranjaysaxena/habit-wallet.git
cd habit-wallet
flutter pub get
flutter test                     # logic and UI tests
flutter run                      # run on a connected phone or emulator
flutter build apk --release      # build an APK
```

Without a signing key, release builds use Android's debug key, which is fine for trying it out. To see the app in a browser with sample data:

```bash
flutter build web -t lib/demo/demo_main.dart --no-web-resources-cdn
```

### Project structure

```
lib/
├── models/      data classes (habits, rules, spends, settings) and JSON
├── logic/       pure functions: wallet ledger, streaks and stats, dates, currency
├── state/       AppState (Provider): every change goes through here and is saved
├── data/        local storage (file on Android, browser storage on web)
├── services/    reminders and the optional Google Drive backup
├── ui/          screens, widgets and theme
└── demo/        sample data for screenshots and the web preview
test/            logic and widget tests
```

Wallet balance, streaks and stats are worked out from the history of what you ticked, never stored. That keeps editing past days and changing amounts consistent.

### Releases and signing

Every push to `main` runs analysis and tests, then builds a signed APK and publishes it as a GitHub release (see [`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml)).

<details>
<summary>Signing key setup</summary>

The release signing key is **not** in this repository. GitHub Actions reads it from four repository secrets (Settings → Secrets and variables → Actions):

| Secret | Value |
|---|---|
| `HW_KEYSTORE_BASE64` | the keystore file, base64-encoded on one line (`base64 -w0 release.jks`) |
| `HW_KEYSTORE_PASSWORD` | keystore password |
| `HW_KEY_ALIAS` | `habitwallet` |
| `HW_KEY_PASSWORD` | key password |

If they're missing, the build stops with an error instead of publishing a wrongly signed APK. Keep your own copy of the keystore and passwords somewhere safe: every update must be signed with the same key, or Android won't install it over the existing app.

For a signed local build, create `android/key.properties` (git-ignored):

```properties
storeFile=/absolute/path/to/release.jks
storePassword=...
keyAlias=habitwallet
keyPassword=...
```

</details>

## Optional: Google Drive backup

The app can keep an automatic copy of your data in your own Google Drive. It uses the `drive.file` permission, so it can only see the one backup file it creates. This is **off by default** and stripped from the build behind the `DRIVE_ENABLED` flag (`lib/config.dart`).

To turn it on:
- Local build: `flutter build apk --release --dart-define=DRIVE_ENABLED=true`
- GitHub builds: add a repository **variable** (not a secret) `DRIVE_ENABLED` = `true` under Settings → Secrets and variables → Actions → Variables.

<details>
<summary>One-time Google Cloud setup (about 10 minutes)</summary>

Google needs to know the app before it lets it use Drive. You only do this once.

1. Go to <https://console.cloud.google.com/> and create a project (e.g. "Habit Wallet").
2. **APIs & Services → Library** → search **Google Drive API** → **Enable**.
3. **APIs & Services → OAuth consent screen** (also called "Google Auth Platform"):
   - User type **External**, app name "Habit Wallet", your email as support and developer contact.
   - Under **Data access / Scopes**, add `https://www.googleapis.com/auth/drive.file`.
   - Under **Audience**, click **Publish app** (to "In production"). `drive.file` is a non-sensitive scope, so Google does not need to review it, and publishing stops your sign-in from expiring every 7 days. If you'd rather stay in "Testing", add your own Gmail as a test user.
4. **APIs & Services → Credentials → Create credentials → OAuth client ID**:
   - Application type: **Android**
   - Package name: `com.paranjay.habit_wallet`
   - SHA-1 certificate fingerprint:
     ```
     F1:30:F7:D2:9B:E9:08:67:66:66:CA:E8:5E:26:99:F8:B5:68:56:12
     ```
   - Create. You don't need to copy anything into the app.
5. In the app: **Settings → Connect Google Drive**, pick your account and allow access.

The app asks for `drive.file` only, so it can see **only the files it creates** and nothing else in your Drive.

If you build with your own signing key, use your key's SHA-1 and your own package name instead.

</details>

## Contributing

Contributions are welcome!

- **Found a bug or have an idea?** [Open an issue](https://github.com/Paranjaysaxena/habit-wallet/issues).
- **Want to send a fix?** Fork the repo, make your change on a branch, and open a pull request. Please run `flutter analyze` and `flutter test` first and add a test for new behaviour.
- **Building your own version?** Use your own signing key and package name.

## Privacy

Habit Wallet has no accounts, no ads, no analytics and no tracking. It never sends your data anywhere. The only exception is the optional Google Drive backup, which writes to your own Drive and only when you turn it on.

## License

Released under the [MIT License](LICENSE). © 2026 Paranjay Saxena
