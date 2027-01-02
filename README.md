# FileMost

FileMost is a cross-platform file-transfer app for **Android, Linux and Windows**. All three clients use the same self-hosted **FileMost Server** API.

## What is implemented in the client

- Email registration and sign-in using a six-digit one-time code.
- Six-digit device pairing code, plus QR pairing (QR is shown on the receiver and can be scanned by the Android/iOS sender; typing the code still works everywhere).
- Pairing works even when both devices are signed in to the same account.
- Cloud-relayed sending between different networks.
- Local-network transfer service is implemented in `lib/services/lan_transfer_service.dart` (covered by tests; the current screens use the internet transfer flow).
- Received files are saved in a FileMost folder under Downloads when available, otherwise in app documents.
- Light Material 3 interface.
- One shared Flutter client codebase and one API contract for Android, Linux and Windows.

## Our own backend (no Supabase)

The backend is a Rust service with SQLite metadata and private file storage on the server disk. It handles email codes, account sessions, pairing codes, transfer permissions, uploads, downloads and cleanup.

The service is included in this repository under `server/`. The current free deployment is **blitz.cloud** (no card, Docker image, HTTPS, `/data` kept folder, sleeps after 30 minutes idle): see [docs/blitz-deploy.md](docs/blitz-deploy.md). **Altare Always Free** (always on) is documented in [docs/altare-deploy.md](docs/altare-deploy.md), and a self-hosted Docker Compose + Caddy setup in [docs/server-deploy.md](docs/server-deploy.md). SMTP credentials are required for email sign-in. GitHub Actions builds/tests the project and publishes the Docker image; it does not host the API or relay files.

## Internet transfer model and limits

Transfers between different networks use an HTTPS relay: the sender uploads to FileMost Server and the recipient downloads the file. This is not peer-to-peer WebRTC.

- Maximum file size is 1 GB by default (`MAX_FILE_BYTES`, up to 1 GiB in the client), with streaming upload/download so large files do not load into server memory. The actual maximum can be lower on hosts with a proxy upload cap (for example Cloudflare-fronted hosts often cap one request near 100 MB); use a direct/self-hosted server for larger files.
- Pairing codes expire after 10 minutes and can be used once; both devices may use the same account.
- A paired transfer session lasts up to 24 hours.
- Login codes expire after 10 minutes and are limited to five verification attempts.
- The receiver should keep the Receive screen open until files arrive.
- Uploads are not resumable yet.

## Build targets

GitHub Actions builds:
- Android release APK
- Linux release bundle and installable `.deb`
- Windows release bundle
- Rust backend tests and Docker image build

The Linux job installs the generated `.deb`, checks linked libraries and runs the app in a virtual display as a startup smoke test. Android, Linux and Windows all receive the same optional `FILEMOST_SERVER_URL` build setting. When it is not supplied, the app asks for the server URL on first launch.

## Security notes

- The API must be exposed over HTTPS. Altare provides HTTPS automatically; the optional self-hosted Caddy setup obtains TLS certificates once the DNS record and public ports are ready.
- Login tokens, pairing codes and email codes are stored hashed on the server.
- Transfer files are stored privately on the server's data volume and removed after the receiver acknowledges a successful download; abandoned sessions are cleaned up periodically.
- HTTPS protects traffic between clients and the server, but files are **not end-to-end encrypted** in this version. The server administrator can access files while they are stored there.
- Keep `.env`, `APP_SECRET`, SMTP credentials and the server's data volume private. Never embed server secrets in Android, Linux or Windows builds.
