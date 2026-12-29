# Kurd Journey online + offline sync — go-live steps & Play notes

Built 28 December 2026 (HeDi approved: app must have both online and
offline). Ships in the day-10 closed-testing update after Google
approval; HeDi tests a test APK first. Nothing here is live until the
steps below are done — an unconfigured build behaves exactly like the
offline-only app (no network calls, "online account coming soon",
no fake buttons).

## How it works

- **Offline first:** all play and progress save on-device as before.
  No account and no internet are ever required to play.
- **Optional account:** email + password (Supabase Auth). On sign-in
  the server progress is pulled, merged with local progress (never
  losing either side), applied locally and pushed back. Later local
  changes mark the account dirty (persisted across restarts) and push
  after a short debounce; failures retry with backoff (15s → 5min).
- **Client choice:** plain Supabase Auth + PostgREST over the `http`
  package, not `supabase_flutter` — only auth + one JSON row are
  needed, so no realtime/storage plugins or extra native surface.
- **Merge rules:** counters/bests (coins, hints, quiz bests, word
  score) take the larger value (spent coins can reappear after sync;
  coins have no real-world value and losing earned coins is worse);
  completed levels / check-in days / history read are unioned;
  per-game stage/activity/missed maps take the larger value per key;
  word-game position takes whichever is further; profile name/city
  prefer this device when set. Device settings (language, sound,
  difficulty, music, app-lock) and feedback text stay local.
- **Delete:** "Delete online account" in the app calls the
  `delete_own_account` RPC (account + server progress gone; local
  progress stays). Local delete still wipes the device and the
  stored session.

## Go-live steps (in order)

1. Supabase dashboard (free project HeDi already has): **SQL Editor**
   → run `docs/supabase-schema.sql` once.
2. **Authentication → Providers → Email:** keep email confirmation
   ON (the app handles "confirm your email, then sign in"), or turn
   it OFF for instant sign-up. Either works; ON is safer.
3. **Project Settings → API:** copy the Project URL and the
   anon/publishable key. Never copy the service-role key into the
   app, GitHub, or chat.
4. CI build passes them at compile time (no keys committed):
   `--dart-define=SUPABASE_URL=https://<project>.supabase.co`
   `--dart-define=SUPABASE_ANON_KEY=<anon key>`
   Put both in GitHub Actions secrets and reference them in the
   workflow HeDi pastes; local test builds use the same flags.
5. Build a **test APK** via CI, HeDi installs and tests: create
   account, play offline (airplane mode), reconnect, check sync
   status, sign in on a second device/browser build and confirm
   progress merged. Only then include it in the day-10 Play update.

## Play Console changes for the same release

- **Data safety:** now collects **email address** (account creation,
  app functionality) and **app activity / in-app progress** synced to
  the account; encrypted in transit; users can delete their account
  and data in-app. No data sold/shared; no ads ID; no payment data.
- **App access / account creation declaration:** declare that the app
  allows account creation (optional; full game playable without one).
- **Privacy policy:** the in-app text is already updated; update the
  hosted `docs/privacy-policy.html` the same way before submitting,
  and keep the URL in Play pointing at the updated page.
- **Permissions:** adds `INTERNET` (normal permission) alongside the
  existing `USE_BIOMETRIC`. The old "zero permissions / no internet"
  wording must be removed from the store listing in the same update.

## Honest limits

- Session tokens are stored in the platform secure store (Android
  Keystore / iOS Keychain via `flutter_secure_storage`, Devin round 8
  fix 29 December 2026), migrated from the old SharedPreferences copy
  on first launch; if secure storage is unavailable the app falls
  back to app-private SharedPreferences so sign-in never breaks.
- MFA is enforced server-side for sensitive RPCs
  (delete_own_account, claim_admin, admin_*) once
  `docs/supabase-aal2-fix.sql` has been run in the live project:
  aal2 is required only when the account has a verified MFA factor,
  so players without MFA are never locked out. claim_admin also
  locks after 5 failed attempts for 15 minutes (same SQL file).
- The website account (Muse Space) and this Supabase account are
  separate systems; progress does not yet sync between web and app.
  The Admin Dashboard for app users is the Supabase dashboard for
  now (service-role side only); a shared admin view needs the web
  side pointed at Supabase later.
- Free-tier Supabase pauses a project after ~1 week with no activity
  (the warning email HeDi received). Once real players sync, it stays
  awake; before launch, open the dashboard occasionally or accept a
  short wake-up delay on first sign-in.
- No password-reset email flow in the app yet (Supabase can send one;
  add a "forgot password" button before public launch).

## Security items 3–8 (29 December 2026)

- **3. Hashed passwords:** the app never stores or logs the password; it is
  sent once over HTTPS to Supabase Auth, which stores only a bcrypt hash.
  The web Space stores PBKDF2-SHA256 (100k iterations, per-user salt).
- **4. MFA:** in-app TOTP two-step via Supabase Auth MFA API (Account →
  online account → "Turn on two-step (MFA)"): enrol with the secret key in
  an authenticator app, confirm with the 6-digit code; later sign-ins ask
  for the code before syncing. Web already has TOTP + passkey.
- **5. Backup:** in-app "Save backup" copies progress JSON to the clipboard
  and "Restore backup" merges a pasted copy back without losing progress.
  Supabase free tier has NO point-in-time restore and pauses after ~1 week
  idle, so this player-held copy plus the synced row are the backup; a paid
  plan would add daily backups. Web has backup export already.
- **6. API keys:** audited 29 December — no secret/service-role key anywhere
  in the app or repo. Only the publishable key ships in the app; it is
  public by design and row-level security is the protection. Signing
  secrets live only in GitHub Actions secrets.
- **7. Anti-attack:** after 5 failed sign-ins the app locks further attempts
  for 5 minutes (then 15/30/60), persisted across restarts, with a clear
  ku/ar/en message. Supabase Auth also rate-limits server-side. Web: 10
  failures / 15 minutes per username + in-app failed-login alerts.
- **8. Deletion:** "Delete account and data" deletes the Supabase account +
  server progress (delete_own_account RPC), signs out, and (checkbox, on by
  default) wipes all local data on the device. Web deletion removes the
  account and linked data across 16 tables behind password (+TOTP).
