# FileMost on Cloudflare

This Worker replaces the Rust/SQLite/local-disk server with Cloudflare Workers, D1 and R2 while preserving the API paths used by Android, Linux and Windows clients.

## Requirements

- A Cloudflare account managed by an adult account holder (follow Cloudflare's age requirements).
- Node.js 20+ and npm.
- A Resend account and verified sender domain for sending login codes to arbitrary users. Cloudflare Email Routing is inbound forwarding, not a general transactional outbound email API.
- Cloudflare Workers, D1 and R2 enabled for the account.

## Create resources

Run from this directory:

```bash
npm install
npx wrangler d1 create filemost-db
npx wrangler r2 bucket create filemost-files
```

Copy the D1 database ID printed by Wrangler into `database_id` in `wrangler.toml`, replacing `REPLACE_WITH_D1_DATABASE_ID`.

Apply the schema:

```bash
npx wrangler d1 migrations apply filemost-db --remote
```

Set secrets (never commit these values):

```bash
npx wrangler secret put APP_SECRET
npx wrangler secret put RESEND_API_KEY
npx wrangler secret put EMAIL_FROM
```

- `APP_SECRET`: generate a random secret of at least 32 characters.
- `RESEND_API_KEY`: API key from Resend.
- `EMAIL_FROM`: a verified sender such as `FileMost <login@your-domain.example>`.

Deploy:

```bash
npm run deploy
```

Wrangler prints the public `workers.dev` URL. Test it by opening `https://YOUR-WORKER.workers.dev/health`. Configure that exact URL in the FileMost app's server address screen. For repeatable client builds, use the same URL as `FILEMOST_SERVER_URL`.

## API compatibility and limitations

- Preserves the client API routes for email code login, session auth, six-digit pairing, upload, list, download and delete.
- Email codes are delivered through Resend; Cloudflare alone does not provide unrestricted transactional outbound email on the free plan.
- File payload limit defaults to 50 MB. Worker request-body limits and account plan limits may be lower than this in some situations; verify with real uploads before public use.
- Files are stored in R2; metadata and authentication state are stored in D1.
- This is a first Cloudflare port. It needs staging tests and security review before public production use. HTTPS is not end-to-end encryption; the service operator can access stored files.
- R2/D1/Workers have usage quotas and may incur charges if limits or paid features are enabled. Check the current Cloudflare dashboard and pricing before enabling billing or accepting public traffic.
