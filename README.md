# FileMost

Cross-platform file transfer for Android, Linux and Windows.

## Project goal
Transfer text, photos, videos and files between devices, including devices connected through different networks.

## Planned architecture
- Flutter application for Android, Linux and Windows.
- WebRTC DataChannels for peer-to-peer transfer.
- A signaling service for exchanging connection information.
- TURN relay fallback when direct peer-to-peer connectivity is unavailable.

## Security
- Keep local `.env` files out of Git.
- Commit only placeholders in `.env.example`.
- Store server-side secrets in the deployment platform's secret manager.
- Never embed long-lived private credentials in client apps.

## Status
Repository initialized. The architecture above is the target design; transfer features and platform builds are not implemented yet.
