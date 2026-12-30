import { spawnSync } from "node:child_process";
import { readFile, writeFile } from "node:fs/promises";
import process from "node:process";

const required = [
  "CLOUDFLARE_API_TOKEN",
  "CLOUDFLARE_ACCOUNT_ID",
  "APP_SECRET",
  "RESEND_API_KEY",
  "EMAIL_FROM",
];

for (const key of required) {
  if (!process.env[key]?.trim()) {
    throw new Error(`Missing required deployment variable: ${key}`);
  }
}
if (process.env.APP_SECRET.length < 32) {
  throw new Error("APP_SECRET must contain at least 32 characters.");
}

function wrangler(args, { allowFailure = false, input } = {}) {
  const result = spawnSync(
    "npx",
    ["wrangler", ...args],
    {
      cwd: process.cwd(),
      env: process.env,
      encoding: "utf8",
      input,
    },
  );

  if (result.stdout) process.stdout.write(result.stdout);
  if (result.stderr) process.stderr.write(result.stderr);
  if (result.error) throw result.error;

  const status = result.status ?? 1;
  if (status !== 0 && !allowFailure) {
    throw new Error(`wrangler ${args.join(" ")} failed with exit code ${status}`);
  }
  return { status, stdout: result.stdout ?? "" };
}

function parseJsonOutput(output) {
  const clean = output.replace(/\u001b\[[0-9;]*m/g, "").trim();
  for (let i = 0; i < clean.length; i += 1) {
    if (clean[i] !== "[" && clean[i] !== "{") continue;
    try {
      return JSON.parse(clean.slice(i));
    } catch {
      // Wrangler may print a status line before its JSON result.
    }
  }
  throw new Error("Could not parse Wrangler JSON output.");
}

function findDatabaseId(value) {
  const pending = [value];
  while (pending.length) {
    const current = pending.pop();
    if (!current || typeof current !== "object") continue;
    if (Array.isArray(current)) {
      pending.push(...current);
      continue;
    }

    const name = current.name ?? current.database_name;
    const id = current.uuid ?? current.database_id ?? current.id;
    if (name === "filemost-db" && typeof id === "string") return id;
    pending.push(...Object.values(current));
  }
  return null;
}

console.log("Checking FileMost D1 database...");
let databases = parseJsonOutput(wrangler(["d1", "list", "--json"]).stdout);
let databaseId = findDatabaseId(databases);

if (!databaseId) {
  console.log("Creating D1 database filemost-db...");
  wrangler(["d1", "create", "filemost-db", "--location", "weur"]);
  databases = parseJsonOutput(wrangler(["d1", "list", "--json"]).stdout);
  databaseId = findDatabaseId(databases);
}
if (!databaseId) {
  throw new Error("D1 database was not found after creation.");
}

const configPath = "wrangler.toml";
const config = await readFile(configPath, "utf8");
if (!/database_id\s*=\s*"[^"]+"/.test(config)) {
  throw new Error("database_id entry is missing from wrangler.toml.");
}
const configured = config.replace(
  /database_id\s*=\s*"[^"]+"/,
  `database_id = "${databaseId}"`,
);
await writeFile(configPath, configured, "utf8");

console.log("Checking FileMost R2 bucket...");
const bucket = wrangler(
  ["r2", "bucket", "info", "filemost-files", "--json"],
  { allowFailure: true },
);
if (bucket.status !== 0) {
  console.log("Creating R2 bucket filemost-files...");
  wrangler(["r2", "bucket", "create", "filemost-files", "--location", "weur"]);
}

console.log("Applying FileMost D1 migrations...");
wrangler(["d1", "migrations", "apply", "filemost-db", "--remote"]);

// Create the Worker before attaching secrets; Wrangler's secret command
// targets an existing Worker.
console.log("Creating/updating FileMost Worker...");
wrangler(["deploy"]);

for (const key of ["APP_SECRET", "RESEND_API_KEY", "EMAIL_FROM"]) {
  console.log(`Updating Worker secret: ${key}`);
  wrangler(["secret", "put", key], { input: `${process.env[key]}\n` });
}

console.log("Publishing final Worker version...");
wrangler(["deploy"]);
console.log("FileMost deployment command completed.");
