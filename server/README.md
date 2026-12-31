# FileMost Server

Self-hosted API used by every FileMost client (Android, Linux, Windows). It replaces Supabase Auth, Edge Functions, Postgres metadata and Storage with one Rust service, SQLite and private disk storage.

## Deploy on Altare Always Free (recommended)

CI publishes `ghcr.io/anonmuslim/filemost:latest` from `server/Dockerfile` (or build locally).
In Altare Console create a Docker image app: image `ghcr.io/anonmuslim/filemost:latest`,
port `8080`, data folder `/data`, variable `BIND=0.0.0.0:8080` plus `APP_SECRET` and
SMTP variables. Use the automatic `https://<app>.go.altare.global` address.
SQLite and uploaded files live under `/data` and persist across redeploys. See
[docs/altare-deploy.md](../docs/altare-deploy.md). Railway instructions are kept in
[docs/railway-deploy.md](../docs/railway-deploy.md) as a reference.

## Deploy on a public Linux server

1. Point a DNS A/AAAA record for your domain to the server public IP.
2. Install Docker Engine and the Docker Compose plugin.
3. Clone the FileMost repository.
4. In the repository root, copy `.env.example` to `.env`.
5. Edit `.env`: set `FILEMOST_DOMAIN`, `ACME_EMAIL`, a unique `APP_SECRET` (at least 32 characters), and SMTP settings.
6. Start the stack from the repository root: `docker compose up -d --build`.
7. Check `https://YOUR_DOMAIN/health`; it should return JSON with `"ok":true`.
8. Set the same HTTPS API address in the FileMost client first-run screen, or build clients with the `FILEMOST_SERVER_URL` variable.

Caddy obtains and renews HTTPS certificates automatically when DNS and ports 80/443 are configured correctly.

## SMTP

The API sends six-digit one-time codes through SMTP. Use a provider account intended for transactional email. Gmail may require an app password when two-step verification is enabled. Never place the SMTP password in a client app or GitHub source.

## API limits and storage

- One-time email codes expire after 10 minutes and have a five-attempt limit.
- Login tokens expire after 30 days and are stored hashed in SQLite.
- Pairing codes expire after 10 minutes, can be claimed once, and are throttled.
- Paired transfer sessions last up to 24 hours.
- One file is limited to 50 MB by default.
- Uploaded files are private on the server disk and removed after receiver acknowledgement.
- Abandoned session data is cleaned hourly.

## Backups and operations

Persist the Docker volume `filemost_data`; it contains both SQLite metadata and files. Back it up securely. The server does not include a public admin panel. Never expose the SQLite file or storage directory over a static web server. Use HTTPS only and rotate `APP_SECRET` only with a planned account/session reset.
