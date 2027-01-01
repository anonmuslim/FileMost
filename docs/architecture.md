# FileMost architecture

## Clients

One Flutter codebase builds three native clients:
- Android APK
- Linux desktop app / Debian package
- Windows desktop app

All use `lib/services/filemost_api.dart` for the same HTTPS API. The client stores only the public API URL and an opaque account session token. The token is sent in an Authorization Bearer header.

## Self-hosted backend

`server/` contains a Rust + Axum service. It uses SQLite for accounts, authentication tokens, pairing sessions and transfer metadata. Uploaded files are stored in a private server directory under random storage names.

### Email authentication

1. Client asks `POST /v1/auth/request-code` to send a six-digit code.
2. Server stores only a keyed hash of that code and sends it through the configured SMTP provider.
3. Client calls `POST /v1/auth/verify-code`.
4. Server consumes the one-time code and returns an opaque random token; only its keyed hash is stored in SQLite.
5. Authenticated API requests use that token as a Bearer credential.

Codes expire after 10 minutes and are limited to five verification attempts. Tokens expire after 30 days.

### Internet file transfer

1. The receiver calls `POST /v1/pairings` and displays a six-digit code and a QR payload `filemost://pair?code=...`.
2. The sender calls `POST /v1/pairings/join` with that code (typed or scanned). The same account may be signed in on both devices.
3. The server binds the one-time code to the sender's authenticated account and extends the session for up to 24 hours.
4. The sender streams files to `POST /v1/sessions/:id/items`; the server streams the request body straight to disk.
5. The receiver polls `GET /v1/sessions/:id/items`, streams the download to disk and acknowledges it with `DELETE /v1/sessions/:id/items/:item_id`.
6. The server removes the stored file after acknowledgement. Expired sessions are cleaned up periodically.

Files are relayed through the server; devices do not need to be on the same Wi-Fi network. This is not peer-to-peer WebRTC. The default per-file limit is 1 GiB (`MAX_FILE_BYTES`); `/health` reports the active value.

## Deployment

The current deployment is blitz.cloud Free (Docker image, HTTPS, kept `/data` folder, sleeps after 30 minutes idle): see [blitz-deploy.md](blitz-deploy.md). The always-on Altare Always Free guide is in [altare-deploy.md](altare-deploy.md); a self-hosted Docker Compose + Caddy setup is in [server-deploy.md](server-deploy.md). Railway instructions are kept in [railway-deploy.md](railway-deploy.md) as a reference. In all cases the app listens on `0.0.0.0:8080` and `filemost.sqlite` + `files/` live under `/data`; SMTP is configured only in environment variables.

## Current limitations

- 1 GiB maximum per file by default (configurable with `MAX_FILE_BYTES`).
- Cloud relay, not peer-to-peer.
- Uploads are not resumable.
- No end-to-end encryption yet; the server operator can access stored files.
- QR scanning is available in the Android/iOS sender; Linux/Windows senders enter the six-digit code.
