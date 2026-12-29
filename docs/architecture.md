# FileMost architecture

## Implemented milestone: local-network transfer

The Flutter client runs on Android, Linux and Windows.

1. The recipient starts a temporary dart:io HTTP server bound to the local IPv4 network interface.
2. FileMost creates a cryptographically random 256-bit token and displays a filemost:// pairing URI as a QR code.
3. The sender scans or pastes the pairing code and verifies the receiver with GET /api/info.
4. The sender streams files with POST /api/upload and optional text with POST /api/text.
5. The recipient saves uploaded files to a FileMost folder in Downloads when supported, falling back to app documents storage.
6. Stopping the receiver closes the server and invalidates the pairing token.

The receiving server only accepts requests carrying the current token. File names are sanitized, existing files are not overwritten, and uploads are streamed to disk with an 8 GiB limit per file.

## Network and security boundaries

- This milestone is for devices on the same trusted local network.
- The local HTTP transfer is not encrypted in transit. The random pairing token prevents unauthenticated uploads but does not replace transport encryption.
- Do not port-forward or expose the temporary receiver port to the public internet.
- Desktop firewalls may need to allow FileMost to accept local connections.
- Android allows local cleartext HTTP for this LAN-only milestone.

## Planned internet architecture

1. **Signaling service** — exchanges short-lived connection metadata and one-time session codes.
2. **WebRTC DataChannel** — encrypted peer-to-peer file transport.
3. **STUN/TURN** — assists NAT traversal and relays traffic when direct peer-to-peer connectivity is not possible.
4. **Server-issued credentials** — TURN secrets remain server-side; clients receive short-lived credentials.

The internet architecture is not deployed or connected yet. It requires a public backend endpoint and TURN service configuration.

## Milestones

- [x] Flutter app shell and coordinated UI.
- [x] Multi-file selection and text sending.
- [x] QR pairing and receiver session.
- [x] LAN upload server, streamed file writes and progress feedback.
- [x] Filename sanitization and non-overwriting saves.
- [x] Unit tests for pairing code parsing and filename safety.
- [ ] Verify actual transfers between Android, Linux and Windows devices.
- [ ] Add public signaling and WebRTC DataChannel support.
- [ ] Deploy STUN/TURN infrastructure and verify across separate networks.
- [ ] Add cancellation, resumable transfer, checksum verification and history.
