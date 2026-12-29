# FileMost

FileMost is a cross-platform file-transfer app for Android, Linux and Windows.

## Current implementation

- Email sign-in and registration using a one-time email code (OTP).
- Six-digit pairing code for device-to-device transfer; no QR scanner is used.
- Pairing codes expire after 10 minutes and can be claimed only once.
- Cross-network transfer through a private Supabase Storage bucket.
- Received files are saved in a FileMost folder under Downloads when available, otherwise in app documents.
- Light Material 3 interface with a simpler send/receive flow.
- Supabase Edge Functions hash pairing codes with a server-only HMAC pepper and throttle code guesses.
- Supabase Row Level Security restricts session metadata and file objects to the paired accounts.

## Internet transfer model and limits

Internet transfers are cloud-relayed: the sender uploads to a private cloud bucket and the recipient downloads from it. Devices do not need to be on the same Wi-Fi network. This is not peer-to-peer WebRTC.

Email sign-in uses a six-digit one-time code sent to the address entered in the app (Gmail addresses work like any other email address). This is email OTP, not a separate Google OAuth button. The Supabase email template and SMTP delivery must be configured before real users can receive codes.

The app currently enforces a **50 MB limit per file** to match the Supabase Free-plan upload ceiling. Larger files need a larger configured project limit and a matching app/schema limit, or a separately implemented peer-to-peer transport. The cloud upload is not resumable yet; keep the app open during a transfer.

## Backend setup required

A successful Flutter build does not by itself activate the cloud service. Create a Supabase project and complete the steps in [docs/cloud-setup.md](docs/cloud-setup.md).

The Android, Linux and Windows builds can be created without backend secrets. On first launch, enter the Supabase Project URL and Publishable key in the app; the settings are saved on that device. Optionally provide `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` as build secrets to preconfigure your own builds. The database, Edge Functions, and SMTP still need a one-time deployment; see [docs/cloud-setup.md](docs/cloud-setup.md).

## Build targets

GitHub Actions builds:
- Android release APK
- Linux release bundle
- Windows release bundle

The workflow runs Flutter unit tests before the Android build.

## Security notes

- The Supabase publishable key is a client key and is protected by database/storage RLS policies. It is not a substitute for access policies.
- The Supabase service-role/secret key and `PAIRING_CODE_PEPPER` must stay server-side. Never add them to Flutter build arguments or commit them.
- Private files are accessible only to the authenticated accounts that belong to the transfer session.
- The cloud bucket is private; HTTPS is used for client-to-Supabase traffic.
- Configure an SMTP provider for reliable production email delivery and change the Supabase email template to send `{{ .Token }}` instead of a magic link.
