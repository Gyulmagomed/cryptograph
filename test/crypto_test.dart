import 'package:flutter_test/flutter_test.dart';
import 'package:cryptograph/crypto/algorithms/kuznechik.dart';
import 'package:cryptograph/crypto/algorithms/magma.dart';
import 'package:cryptograph/crypto/algorithms/stribog.dart';

void main() {
  group('Kuznechik Tests', () {
    test('Key validation', () {
      var kuznechik = Kuznechik();
      expect(kuznechik.validateKey(List.filled(32, 0)), isTrue);
      expect(kuznechik.validateKey(List.filled(16, 0)), isFalse);
    });

    test('Encrypt/Decrypt test', () {
      var kuznechik = Kuznechik();
      var key = List.filled(32, 0x88);
      var data = List.filled(16, 0x11);
      
      var encrypted = kuznechik.encrypt(data, key);
      var decrypted = kuznechik.decrypt(encrypted, key);
      
      expect(decrypted, equals(data));
    });
  });

  group('Stribog Tests', () {
    test('Hash test', () {
      var stribog = Stribog();
      var data = 'Hello, World!'.codeUnits;
      
      var hash256 = stribog.hash(data, length: 256);
      expect(hash256.length, equals(64)); // 256 бит = 64 hex символа
      
      var hash512 = stribog.hash(data, length: 512);
      expect(hash512.length, equals(128)); // 512 бит = 128 hex символов
    });
  });
}