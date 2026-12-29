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
}
