# Google Calendar API Configuration

MithPoint works **100% offline** without a Google account. Google Calendar integration is optional and uses OAuth 2.0 via `google_sign_in` and `googleapis` (`calendar/v3`) with the minimal read-only scope:

- `https://www.googleapis.com/auth/calendar.readonly`

No API keys, OAuth client secrets, or private credentials are hardcoded in the repository.

---

## Google Cloud Console Setup

1. Open [Google Cloud Console](https://console.cloud.google.com/) and create or select a project.
2. **Enable the API**:
   - Go to **APIs & Services → Library**.
   - Search for **Google Calendar API** and click **Enable**.
3. **Configure OAuth Consent Screen**:
   - Go to **APIs & Services → OAuth consent screen**.
   - Choose **External** (or Internal for Workspace).
   - Fill in App Name (`MithPoint`), User Support Email, and Developer Contact.
   - Add the scope: `.../auth/calendar.readonly`.
   - If in Testing mode, add your Google account under **Test users**.
4. **Create an Android OAuth 2.0 Client ID**:
   - Go to **APIs & Services → Credentials → Create Credentials → OAuth client ID**.
   - Application type: **Android**.
   - Package name: `com.mithpoint.mithpoint`
   - SHA-1 certificate fingerprint: run `keytool -list -v -keystore <your-keystore> -alias <alias>` (for debug builds, `%USERPROFILE%\.android\debug.keystore` with password `android`).
5. **Test Sync in MithPoint**:
   - Open **More → Google Calendar → Connect Google**.
   - Sign in and grant read-only Calendar permission.
   - Events are cached locally in `calendar_events` and linked into `activity_events` without duplicates.
