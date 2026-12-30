# Deploy your own FileMost Server

This replaces the previous Supabase setup. There is one shared backend for Android, Linux and Windows.

## What is needed

- A public Linux server or VPS with Docker Engine and Docker Compose.
- A domain name with an A/AAAA DNS record pointing to that server.
- Ports 80 and 443 reachable from the internet.
- An SMTP account/provider for sending one-time sign-in codes.

GitHub Actions does not host the API. The server must be deployed on a machine that stays online.

## Deployment

1. Clone the public repository onto the server:
   `git clone https://github.com/anonmuslim/FileMost.git`
2. Enter the repository directory and create the private environment file:
   `cp .env.example .env`
3. Edit `.env`:
   - `FILEMOST_DOMAIN`: your domain, for example `files.example.com`.
   - `ACME_EMAIL`: email for TLS certificate notices.
   - `APP_SECRET`: a unique random value of at least 32 characters.
   - `SMTP_HOST`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_FROM`: SMTP connection details.
4. Start the server and HTTPS proxy:
   `docker compose up -d --build`
5. Check the service:
   `curl https://YOUR_DOMAIN/health`
   The response should contain `"ok":true`.
6. On each FileMost client, enter `https://YOUR_DOMAIN` as the FileMost Server address on first launch.

Caddy requests and renews HTTPS certificates automatically when DNS and ports are configured correctly.

## SMTP notes

SMTP credentials stay in the server's private `.env` file. They must never be embedded in the mobile or desktop clients, committed to Git or pasted into chat. Choose an SMTP service that allows sending transactional login codes. Gmail may require an app password if the account has two-step verification.

## Data and backups

The Docker volume `filemost_data` contains the SQLite database and received files. Back it up securely. Do not mount this directory into a public static file server. Files are not end-to-end encrypted in the current version; the server administrator can read them while they are stored.

## Client builds

The normal GitHub Actions workflow builds all three clients. Optionally add a repository Actions secret named `FILEMOST_SERVER_URL` with your public HTTPS API address to preconfigure builds. Without that secret, clients ask for the API address on first launch.
