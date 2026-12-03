# Google Calendar API Configuration

MithPoint works **100% offline** without a Google account. Google Calendar integration is optional and uses OAuth 2.0 via `google_sign_in` and `googleapis` (`calendar/v3`) with the minimal read-only scope:

- `https://www.googleapis.com/auth/calendar.readonly`

No API keys, OAuth client secrets, or private credentials are hardcoded in the repository.

---

## Google Cloud Console Setup

1. Open [Google Cloud Console](https://console.cloud.google.com/) and create or select a project.
2. **Enable the API**:
   - Go to **APIs & Services → Library**.
