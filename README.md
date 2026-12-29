# FileMost

Cross-platform file transfer app for Android, Linux and Windows.

## Current functionality

- Choose multiple files using the native file picker.
- Send plain text messages.
- Start a temporary receiving server on the recipient device.
- Pair devices with a QR code or copied connection code.
- Stream files to disk instead of loading the whole file into memory.
- Show upload progress and received-item details.
- Save received files in a FileMost folder inside Downloads when that folder is available; otherwise use the app documents directory.
- Use a random 256-bit pairing token that is invalidated when receiving is stopped.

## Current network limitation

**The current transfer implementation works on the same local network (for example, both devices on the same Wi-Fi).** It does not yet transfer files between unrelated networks or over the public internet.

Internet mode requires a publicly reachable signaling/backend service and STUN/TURN infrastructure, plus a WebRTC DataChannel implementation. Those services must be deployed and configured; their credentials must not be embedded in the app. A successful Flutter build alone does not mean internet transfer is available.

## Build targets

GitHub Actions builds:
- Android release APK
- Linux release bundle
- Windows release bundle

The workflow also runs the Dart unit tests in the Android job.

## Security notes

- The LAN receiver uses a random, short-lived pairing token.
- The current LAN data channel is HTTP on the local network; use a trusted Wi-Fi network. Do not expose the receiver port directly to the public internet.
- Android cleartext HTTP is enabled only to permit local-network transfers in this milestone.
- Keep .env files out of Git. The .env.example file contains placeholders only.
- Future internet mode must use encrypted WebRTC DataChannels and server-issued short-lived TURN credentials.
