# Habit Wallet for Claude

A web version of Habit Wallet that runs as a Claude app and keeps its data in a **Google Sheet in your own Google Drive**. It has the same habits, streaks, sick days, virtual wallet, spends and analytics as the Android app.

## How the data is stored

| Sheet | Who can see it | What it's for |
| --- | --- | --- |
| [Habit Wallet template](https://docs.google.com/spreadsheets/d/1-1DeArORkQzYQUcJhndkh7xb5N4ryLC11qksrXDWEMQ/edit) | Anyone with the link (view only) | The empty starting point. The app copies it when you choose **Make my sheet**. |
| Your own copy | Only you | Holds your habits, check-ins, spends and settings. |

The sheet has one tab per table:

- **Summary:** wallet balance and totals (formulas).
- **Habits:** name, emoji, days, cash per day, "deduct if missed", start date, archive date, note, colour.
- **Check-ins:** one row per habit per day done.
- **Spends:** date, amount, category, note.
- **Categories:** spend categories with emoji and colour.
- **Sick days:** dates when misses are excused.
- **Settings:** currency, starting balance, week start, theme.

You can type rows straight into the sheet, such as a check-in (date plus habit name) or a spend. The app picks them up on its next load and fills in the grey ID columns. Please don't edit the ID or **App data** columns yourself.

## Using it

1. Open the app in Claude and allow the Google Sheets and Google Drive connectors.
2. Choose **Make my sheet** to copy the template, or paste the link of a Habit Wallet sheet you already have.
3. To bring over your Android data: in the Android app, go to **Settings → Export backup file**. Then in the web app, go to **Settings → Bring over your Android data** and choose that file.

Changes save to the sheet a moment after you make them. If you go offline, or Google doesn't answer, they stay on the device and save when the connection is back.

## Files

| File | What it does |
| --- | --- |
| `index.html` | Page layout and styles (light and dark). |
| `logic.js` | Wallet, streak and stats rules (a port of the Android `lib/logic`). |
| `store.js` | Reads and writes the Google Sheet, with a local cache, save queue and error handling. |
| `app.js` | The screens: Today, Stats, Wallet, Settings and the editors. |
| `sheet-template.json` | How to build the template sheet, used if copying the template fails. |

Reminders are only available in the Android app.
