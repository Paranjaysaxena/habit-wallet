# Habit Wallet 🪙

A clean habit tracker for Android with a **virtual cash wallet**:

- Every habit has an emoji, a colour and a **cash amount**.
- Each scheduled day you **do** the habit, that amount is **credited** to your wallet.
- Each scheduled day you **miss** it, the amount is **deducted** (today stays "pending" until midnight).
- Log real-life purchases as **spends** to take cash out of the wallet, and see **where you spent it**.
- All money is virtual. Nothing is connected to any bank or payment service.

Data is stored on the phone. An automatic copy in your **Google Drive** is built in but **turned off by default** (see "Enabling Google Drive backup").

## Features

**Habits**
- Emoji icon (picker or type any emoji), colour, name, note
- Schedule: every day, or specific weekdays (with Weekdays / Weekends / Mon·Wed·Fri shortcuts)
- Per-habit reminder notification time
- Start date (set it in the past to fill in earlier days)
- Mark any past scheduled day as done from the week strip or the habit's calendar; the wallet recalculates
- Edit amount/days "from today" (history keeps old values) or "apply to past days"
- Archive (keeps history, stops earning/costing), restore, delete, reorder
- **Sick days:** on the Today card tap "Mark sick day" (any day, past or future). Habits not done that day cost nothing and don't break streaks; habits you still did earn as usual. Tap Undo to remove it.

**Analytics**
- Today: progress ring, cash earned and still at stake
- Per habit: current and best streak, completion rate, times done, cash earned and lost, month calendar, last 12 weeks chart, consistency heatmap
- Overall (7D / 30D / 90D / All): completion rate, check-ins, perfect days, daily completion chart, consistency map, best weekdays, habit leaderboard

**Wallet**
- Balance, this month's earned, missed and spent
- Activity history with filters (earned / missed / spends)
- Spends with category, note and date; editable categories with emojis
- Insights: spending by category (donut), biggest spends, balance trend, monthly cash flow
- Currency dropdown in Settings (₹, $, €, £, ¥ and more, or Coins / Points)

**Data**
- Local storage (atomic writes + previous-version backup file)
- Google Drive backup: `Habit Wallet/habit_wallet_backup.json` in your Drive, updated automatically after changes and at least daily; one-tap restore
- Export / import a backup file manually

## Install the APK

1. On your phone, open this repo's **Releases** page (`https://github.com/Paranjaysaxena/habit-wallet/releases`).
2. Download the latest `HabitWallet-….apk`.
3. Open it. If Android asks, allow your browser or Files app to "install unknown apps".

Every push to `main` builds a new signed APK through GitHub Actions (see `.github/workflows/build-apk.yml`). Analysis and all tests must pass first. New versions install over the old one and keep your data.

## Enabling Google Drive backup

Drive backup is behind a build flag, `DRIVE_ENABLED` (see `lib/config.dart`). With it off (the default), the app stores data only on the phone, the Drive section doesn't appear in Settings, and the Drive code is stripped from the build. Use **Settings → Export backup file** to keep a manual copy.

To turn it on later:
- Local build: `flutter build apk --release --dart-define=DRIVE_ENABLED=true`
- GitHub builds: in the repo, go to **Settings → Secrets and variables → Actions → Variables** and add `DRIVE_ENABLED` = `true`, then re-run the workflow.

Do the Google Cloud setup below first.

## One-time Google Drive setup (about 10 minutes)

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

## Development

```bash
flutter pub get
flutter analyze
flutter test                     # logic + UI tests
flutter build apk --release      # signed with your key if android/key.properties exists, else the debug key
flutter build web -t lib/demo/demo_main.dart --no-web-resources-cdn   # browser preview with sample data
```

### Signing key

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

### Wallet rules (exact)

- Done on a scheduled day → +amount (today included, credited as soon as you tick it)
- Not done on a scheduled day **before today** → −amount
- Today, not done yet → pending (no deduction until the day is over)
- Habits with "Deduct cash if missed" off never cost anything
- Sick days: nothing is deducted for habits not done that day, streaks are kept and completion rates skip them
- Days that aren't scheduled, days before the start date and archived days never count
- Changing a habit's amount or days applies from today unless you switch on "Also apply to past days"
- Balance = starting balance + all credits − all deductions − all spends (it can go negative)

## Contributing

Issues and pull requests are welcome. Before opening a pull request, run `flutter analyze` and `flutter test`. If you build your own copy, use your own signing key (see [Signing key](#signing-key)) and your own package name.

## License

[MIT](LICENSE) © 2026 Paranjay Saxena
