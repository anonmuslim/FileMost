# FileMost on Cloudflare

This Worker replaces the Rust/SQLite/local-disk server with Cloudflare Workers, D1 and R2. The deployment script creates the D1 database and R2 bucket when they do not already exist, applies migrations, configures Worker secrets, and deploys the Worker.

## Cloudflare Workers Builds settings

Set the project root directory to `cloudflare` and use:

- Build command: `npm install`
- Deploy command: `npm run deploy`
- Preview command: `npx wrangler dev`

## Required build environment variables / secrets

Add these in the Cloudflare build environment. Do not commit them or paste them into chat.

- `CLOUDFLARE_API_TOKEN`: a scoped API token for the account.
- `CLOUDFLARE_ACCOUNT_ID`: the Cloudflare account ID.
- `APP_SECRET`: a random value of at least 32 characters. Keep it stable between deployments.
- `RESEND_API_KEY`: API key for Resend.
- `EMAIL_FROM`: a sender address verified in Resend, for example `FileMost <login@your-domain.example>`.

The Cloudflare token needs access to manage the Worker, create/manage D1 databases, and create/manage R2 buckets. Use the narrowest account scope possible. Because the deployment creates the Worker if it does not yet exist, the token must also have permission to create Workers. Cloudflare may label these permissions/roles differently in its dashboard.

For an existing Worker, Cloudflare documents the Workers Editor role for deployment; creating a new Worker requires Workers Admin at the product scope. D1 and R2 permissions are required for the resource-provisioning steps. See the [Cloudflare Workers authorization guide](https://developers.cloudflare.com/workers/authorization/) and [API token permissions](https://developers.cloudflare.com/fundamentals/api/reference/permissions/).

## Email delivery

Login codes are sent through Resend. Cloudflare does not provide unrestricted transactional outbound email for this application by itself. To send login codes to arbitrary users, the sender domain must be verified with Resend. A test sender may have recipient restrictions.

## Deployment behavior

The script is safe to re-run: it reuses the named D1 database and R2 bucket, applies only pending migrations, updates the three Worker secrets, and deploys. It writes the discovered D1 ID into the checked-out build's `wrangler.toml`; it does not commit account identifiers or credentials back to the repository.

## Limits and security

- File payload limit defaults to 50 MB. Verify real uploads against the account's current Worker request-body limits before public use.
- Files are stored in R2; metadata and authentication state are stored in D1.
- HTTPS is not end-to-end encryption; the service operator can access stored files.
- This is an initial Cloudflare port. Run staging tests and a security review before public production use.
- Cloudflare and Resend have quotas and may incur charges depending on plan and usage. Check account pricing/limits before enabling public traffic.
