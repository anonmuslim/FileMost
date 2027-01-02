# FileMost on one local network and across the internet

FileMost has a LAN service in `lib/services/lan_transfer_service.dart` and an internet transfer flow in the app. The current screens use the internet transfer flow; the LAN service is kept for future UI wiring and is covered by `test/lan_transfer_service_test.dart`.

- **Internet transfer:** sign in with email, open Получить on the receiving device and share its six-digit code (or let the Android/iOS sender scan the QR code shown there). On the sending device choose Отправить and enter that code. This route uses the self-hosted FileMost Server and works across different networks once the server is deployed. Both devices may be signed in to the same account.
- **Local-network transfer:** both devices can use the LAN receiver on the same trusted Wi-Fi network. The receiving device shows its local connection details; the sender uses the displayed FileMost connection code.

Received files are placed in Downloads/FileMost when the platform exposes a writable Downloads directory. On platforms where that is not available, FileMost uses its application documents folder.

## Troubleshooting

- If internet sign-in or cloud transfer fails, check that the FileMost Server URL is correct and that `https://YOUR_DOMAIN/health` responds with `"ok":true`.
- If email codes do not arrive, check the SMTP settings on the server. SMTP credentials belong only in the server's private `.env` file.
- If no local address is found, connect the device to Wi-Fi and retry.
- Make sure both devices are on the same network and that the router does not isolate wireless clients.
- On Linux or Windows, allow FileMost through the local firewall when prompted.
- Keep the receiving screen open until the transfer finishes.

The local HTTP route is intended for a trusted private network only. Do not port-forward or expose the temporary LAN receiver port to the public internet.
