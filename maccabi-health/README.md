# maccabi-health

Claude reads your family's Maccabi Healthcare Services (מכבי שירותי בריאות) records straight from Maccabi Online, and,
only after you say OK for each one, makes changes for you.

**Unofficial.** Not affiliated with or endorsed by Maccabi. It uses the same web API the Maccabi Online site uses, with
your own sign-in. Medical answers it gives are explanations, not diagnoses: only your doctor diagnoses.

## What it can do

| Read (no confirmation) | Change (your OK every time) |
|---|---|
| Form 17 / התחייבות commitments and their PDF | Book an appointment |
| Medical approvals and consultant answers | Move an appointment (same doctor) |
| Referrals (הפניות), open and used | Cancel an appointment |
| Doctor visit summaries (סיכום ביקור) | Visit without a card (ביקור ללא כרטיס, valid 14 hours) |
| Prescriptions (מרשמים) | Message a doctor or the office (quota shown first) |
| Lab and test results (תוצאות בדיקות), explained in plain words | Request a Form 17 |
| Doctor inquiries, future appointments, free slots | |
| Vaccinations (חיסונים), lab trends over time, medicines bought, letters from Maccabi | |

Status: reads, booking, moving, cancelling and the visit without a card were verified on a live account. The
doctor message and the Form 17 request are mapped from the site's own code but have no verified real send yet.

Asked for something it doesn't know yet, the skill finds it in the site's own code (`sitecode`, reads only), tries it
with your OK, and saves the recipe in `references/learned.md`.

## Setup

1. **Node 20+** on macOS or Linux.
2. **People** — `~/.config/maccabi/people.json`, mode 600 (`chmod 600`). One entry per person you manage:
   ```json
   {
     "me":    {"id": "<9-digit ID number>"},
     "child": {"via": "me", "member_id": "<the child's member id>"},
     "mom":   {"id": "<9-digit ID number>", "login": ["password"], "phone_suffix": "12"}
   }
   ```
   - `via`: a child linked to a parent's Maccabi account is read through the parent's sign-in.
   - `login`: sign-in methods to try, in order (default `["password", "sms"]`).
   - `phone_suffix`: when the account lists several phones, the last digits of the one that gets the SMS.
3. **Passwords** (recommended: unattended sign-in). Maccabi Online still offers "כניסה עם סיסמה" (sign in with a
   password). Store each person's password; nothing is shown on screen:
   - macOS: `security add-generic-password -U -s maccabi-password -a <ID number> -w` (prompts for the password)
   - Linux: a file `~/.config/maccabi/secrets/maccabi-password.<ID number>`, mode 600
4. **SMS sign-in** (optional, for someone with no password). The CLI asks Maccabi to text a one-time code and reads it
   from an [ntfy](https://ntfy.sh) topic that receives your phone's SMS (for example an Android automation that forwards
   each SMS with the title `SMS <sender>`). Set `MACCABI_NTFY_URL` to the topic URL and store a read-only token in the
   Keychain service `maccabi-ntfy-token` (or `MACCABI_NTFY_TOKEN`; `MACCABI_NTFY_KEYCHAIN` renames the service). Only
   messages titled `SMS Maccabi-OTP`, newer than the sign-in, are used. Without a relay, store a password.
   **Keep the relay private:** use a self-hosted or access-controlled topic (never an open public topic), forward only
   the `Maccabi-OTP` sender (not all SMS: bank codes travel the same way), and give the CLI a read-only token. The URL
   must be `https://` (the token is sent to it).
5. Check: `node scripts/maccabi.mjs self-test` prints `self-test ok`.

## Safety

- **No retries on a refused sign-in.** One refused password or code stops all sign-ins for that person until you run
  `node scripts/maccabi.mjs unlock <person>` (repeated wrong attempts lock the account at Maccabi).
- **Every sign-in logs that person out** of the Maccabi app and site once: Maccabi allows one session per person.
- **Writes are allow-listed and confirmed:** each change prints a preview and a one-time confirm code; nothing is sent
  until Claude runs it again with that code, after you said OK. Every send is logged in `~/.config/maccabi/writes.log`.
- Claude is told never to print ID numbers, tokens, cookies or codes, and never to read a Maccabi PDF whole (their header
  holds your ID, phone and address).
- Everything stays on your machine: sessions in `~/.config/maccabi/sessions/` (600), cached ≤ 57 minutes.

## Credits

The sign-in module (`scripts/vendor/maccabi-session.mjs`) comes from
[RoniRachmani/health-records-export-for-maccabi](https://github.com/RoniRachmani/health-records-export-for-maccabi)
(MIT; commit in `vendor/SOURCE-SHA`, license in `vendor/LICENSE-maccabi-session`). The sign-in chain was first documented
by [orenyomtov/maccabi-health](https://github.com/orenyomtov/maccabi-health) (MIT).
