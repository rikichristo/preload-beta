# Notifications (to build next)

Requested by Riki, 9 Dec 2026, Yas Marina F2 test.

## What it must do

### 1. Tell the team when a driver has filled in their notes
- Who gets it: the coach, plus every engineer linked to that driver.
- When: the moment the driver presses **Send** on:
  - the Pre-Event Brief,
  - each Event Brief session (Day 1 AM, Day 1 PM…),
  - the Post-Event Report.
- Message: "Noel León sent his Day 1 AM session brief". Tapping it opens that brief.
- Nice to have: when a coach or engineer adds a team note, the driver gets "Stu added a note to your Day 1 AM brief".

### 2. Remind drivers who haven't filled anything in
Sent only if the brief isn't **sent** yet:

| Brief | First reminder | Second reminder |
|---|---|---|
| Pre-Event Brief | 20:00 the evening before day 1 | 07:30 on day 1 |
| Event Brief, each session | 30 min after the session ends | 90 min after the session ends |
| Post-Event Report | 10:00 the day after the event | 18:00 the same day |

- Times are local to the track.
- If a driver still hasn't sent after the second reminder, the coach gets one line: "Brando hasn't sent his Day 1 PM brief yet."

### 3. Settings
- Each person can turn notifications on or off from Account.
- No reminders between 22:00 and 07:00, apart from the Pre-Event reminder at 07:30.

## How it fits this build
- Drivers and staff add Preload to their home screen. iPhone needs iOS 16.4 or later, and web push only works from the home-screen app, not from Safari.
- Push subscriptions already have a table, `rh_push_subs`. The Driver Hub's `rh-remind` Supabase Edge Function and service worker are the starting point: copy them across and give Preload its own VAPID keys.
- **Staff alerts:** a database trigger on `rh_briefs` fires when `status` changes to `sent`, and calls the Edge Function through `pg_net`.
- **Reminders:** a `pg_cron` job every 15 minutes checks the sessions in `rh_events.sessions` against `rh_briefs`. A `rh_push_log` table records each send, so no reminder goes out twice.
- The Account page's "Turn on reminders" card is already in the code; it was switched off in Preload because push wasn't set up.
