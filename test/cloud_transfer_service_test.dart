import 'package:flutter_test/flutter_test.dart';
import 'package:filemost/services/cloud_transfer_service.dart';

void main() {
  group('CloudTransferService.safeFilename', () {
    test('removes path traversal and invalid filename characters', () {
      expect(
        CloudTransferService.safeFilename(r'..\folder\my?file.txt'),
        'my_file.txt',
      );
    });

    test('returns a fallback for an empty name', () {
      expect(CloudTransferService.safeFilename(''), 'file');
    });

    test('limits very long filenames', () {
      expect(
        CloudTransferService.safeFilename('a' * 220).length,
        180,
      );
    });
  });

  group('CloudTransferService pairing QR', () {
    test('round-trips the pairing code through the QR payload', () {
      final payload = CloudTransferService.pairingQrData('123456');
      expect(CloudTransferService.parsePairingCode(payload), '123456');
    });

    test('accepts raw digits, links and text around the code', () {
      expect(CloudTransferService.parsePairingCode(' 654321 '), '654321');
      expect(
        CloudTransferService.parsePairingCode('filemost://pair/654321'),
        '654321',
      );
      expect(
        CloudTransferService.parsePairingCode('Код FileMost: 654321'),
        '654321',
      );
    });

    test('rejects payloads without a six-digit code', () {
      expect(CloudTransferService.parsePairingCode('12345'), isNull);
      expect(CloudTransferService.parsePairingCode('abcdef'), isNull);
    });
  });
}
