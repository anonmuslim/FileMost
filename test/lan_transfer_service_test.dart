import 'package:flutter_test/flutter_test.dart';
import 'package:filemost/services/lan_transfer_service.dart';

void main() {
  group('TransferTarget', () {
    test('parses a FileMost pairing code', () {
      const token = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
      final target = TransferTarget.parse(
        'filemost://connect?host=192.168.1.20&port=45678&token=$token',
      );
      expect(target.host, '192.168.1.20');
      expect(target.port, 45678);
      expect(target.token, token);
      expect(target.baseUri.toString(), 'http://192.168.1.20:45678');
    });

    test('rejects pairing codes without a token', () {
      expect(
        () => TransferTarget.parse(
          'filemost://connect?host=192.168.1.20&port=45678',
        ),
        throwsFormatException,
      );
    });

    test('rejects invalid ports', () {
      expect(
        () => TransferTarget.parse(
          'filemost://connect?host=192.168.1.20&port=70000&token=012345678901234567890123',
        ),
        throwsFormatException,
      );
    });
  });

  group('safeFilename', () {
    test('removes path traversal and invalid filename characters', () {
      expect(LanTransferService.safeFilename('../../photo?.jpg'), 'photo_.jpg');
    });

    test('uses a fallback for an empty name', () {
      expect(LanTransferService.safeFilename(''), 'file');
    });
  });
}
