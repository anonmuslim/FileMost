# FileMost architecture

## Target

Transfer text, photos, videos and arbitrary files between Android, Linux and Windows devices, including devices connected to different networks.

## Planned components

1. **Flutter client** — shared interface and platform-specific file access.
2. **Signaling service** — exchanges short-lived connection metadata so peers can find and negotiate with each other. It does not need to carry file contents during a successful direct connection.
3. **WebRTC DataChannel** — encrypted peer-to-peer data transport.
4. **STUN/TURN** — helps establish connectivity through NAT. TURN relays traffic when a direct route cannot be established.

## Security rules

- Never commit env files containing real credentials.
- The example env file contains placeholders only.
- Keep TURN shared secrets on the server. Issue short-lived TURN credentials to clients.
- Do not embed API keys, signing keys, or long-lived private credentials in APK/desktop builds.
- Validate peer/session codes and apply limits to signaling requests.

## Milestones

- [x] Create repository and initial Flutter app shell.
- [ ] Add file selection and platform permissions.
- [ ] Add signaling service and short-lived session codes.
- [ ] Add WebRTC DataChannel transfer and progress reporting.
- [ ] Add TURN fallback and test across separate networks.
- [ ] Add integrity checks, cancellation and transfer history.
- [ ] Verify Android, Linux and Windows builds.
