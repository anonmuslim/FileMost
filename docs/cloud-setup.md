# FileMost cloud setup (Supabase)

This setup is required once for the project owner. Do not send server keys or passwords in chat.

## 1. Create a Supabase project

Create a project in the Supabase dashboard. In Project Settings → API, copy:
- Project URL
- Publishable key (the client key; not the secret/service-role key)

In the GitHub repository settings, add these Actions secrets:
- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`

Every new Android/Linux/Windows build will then include these two public client settings. The publishable key is designed for client applications; database and storage access is still restricted by RLS.

## 2. Create the tables and private bucket

Open the project's SQL Editor. Copy and run the complete file:

`supabase/migrations/202612290001_filemost_cloud.sql`

It creates the transfer-session tables, access policies, a pairing-attempt throttle, and the private `filemost-transfers` bucket. The bucket and app currently limit each file to 50 MiB.

## 3. Configure email codes

In Authentication → Email Templates, edit the confirmation / magic-link email template so the message contains the one-time token variable:

```html
<h2>Your FileMost code</h2>
<p>Enter this code in FileMost:</p>
<h1>{{ .Token }}</h1>
```

Set the email OTP length to 6 digits in Authentication settings. Supabase's OTP flow creates a user when one does not exist and signs in an existing user, so the same app screen supports registration and login.

For production delivery, configure your own SMTP provider in the Supabase Auth settings. The built-in test email service is rate-limited and is not intended for public production use.

## 4. Set server-only secrets and deploy functions

Install the Supabase CLI on a trusted computer, authenticate, and link this repository to the project:

```sh
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase secrets set PAIRING_CODE_PEPPER="$(openssl rand -hex 32)"
supabase functions deploy create-pairing
supabase functions deploy join-pairing
```

The functions also use the project URL, anonymous key, and service-role key from the Supabase Edge Function environment. Never pass the service-role key to Flutter and never put it in GitHub build secrets.

## 5. Build and verify

After the two GitHub Actions secrets and the Supabase backend are configured, run the **Build FileMost** workflow with `workflow_dispatch` or push a commit. Download the new APK artifact. It is ready for cloud login only when the build contains the project URL and publishable key and the Supabase SQL + Edge Functions have been deployed.

Test with two accounts/devices on different networks:
1. Sign in on both using the email code.
2. On the receiving device tap **Получить** and share the six-digit code.
3. On the sending device tap **Отправить**, enter the code, choose a file smaller than 50 MiB and send it.
4. Keep the receiving screen open until the file appears.

## Current limitations

- 50 MiB maximum per file.
- Cloud relay, not peer-to-peer WebRTC.
- The receiver screen must stay open while waiting for downloads.
- Uploads are not resumable yet.
- Expired/abandoned objects need periodic cleanup; set a retention/cleanup job before opening the service to a large public audience.
