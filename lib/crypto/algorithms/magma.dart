import '../core/crypto_base.dart';

class Magma implements CryptoAlgorithm {
  @override
  String get name => 'ГОСТ 34.12-2015 "Магма"';

  @override
  List<int> get supportedKeyLengths => [256];

  @override
  List<String> get supportedModes => ['ECB', 'CBC'];

  final List<List<int>> _sBox = [
    [12, 4, 6, 2, 10, 5, 11, 9, 14, 8, 13, 7, 0, 3, 15, 1],
    [6, 8, 2, 3, 9, 10, 5, 12, 1, 14, 4, 7, 11, 13, 0, 15],
    [11, 3, 5, 8, 2, 15, 10, 13, 14, 1, 7, 4, 12, 9, 6, 0],
    [12, 8, 2, 1, 13, 4, 15, 6, 7, 0, 10, 5, 3, 14, 9, 11],
    [7, 15, 5, 10, 8, 1, 6, 13, 0, 9, 3, 14, 11, 4, 2, 12],
    [5, 13, 15, 6, 9, 2, 12, 10, 11, 7, 8, 1, 4, 3, 14, 0],
    [8, 14, 2, 5, 6, 9, 1, 12, 15, 4, 11, 0, 13, 10, 3, 7],
    [1, 7, 14, 13, 0, 5, 8, 3, 4, 15, 10, 6, 9, 12, 11, 2]
  ];

  @override
  bool validateKey(List<int> key) {
    return key.length == 32;
  }

  int _t(int value) {
    var result = 0;
    for (var i = 0; i < 8; i++) {
      var nibble = (value >> (4 * i)) & 0xF;
      var substituted = _sBox[i][nibble];
      result |= substituted << (4 * i);
    }
    return result;
  }

  int _rotateLeft32(int value, int shift) {
    shift = shift % 32;
    return ((value << shift) & 0xFFFFFFFF) | (value >> (32 - shift));
  }

  List<int> _splitKey(List<int> key) {
    if (key.length < 32) {
      key = List<int>.from(key)..addAll(List<int>.filled(32 - key.length, 0));
    }
    
    var subkeys = List<int>.filled(8, 0);
    for (var i = 0; i < 8; i++) {
      var offset = i * 4;
      if (offset + 3 < key.length) {
        subkeys[i] = (key[offset] << 24) |
                    (key[offset + 1] << 16) |
                    (key[offset + 2] << 8) |
                    key[offset + 3];
      }
    }
    return subkeys;
  }

  int _encryptBlock(int block, List<int> subkeys) {
    var left = (block >> 32) & 0xFFFFFFFF;
    var right = block & 0xFFFFFFFF;

    for (var round = 0; round < 32; round++) {
      var keyIndex = (round < 24) ? round % 8 : 7 - (round % 8);
      var key = subkeys[keyIndex];

      var temp = left;
      var f = (_rotateLeft32((left + key) & 0xFFFFFFFF, 11)) & 0xFFFFFFFF;
      f = _t(f);
      
      left = right ^ f;
      right = temp;
    }

    return (left << 32) | (right & 0xFFFFFFFF);
  }

  int _decryptBlock(int block, List<int> subkeys) {
    var left = (block >> 32) & 0xFFFFFFFF;
    var right = block & 0xFFFFFFFF;

    for (var round = 31; round >= 0; round--) {
      var keyIndex = (round < 24) ? round % 8 : 7 - (round % 8);
      var key = subkeys[keyIndex];

      var temp = right;
      var f = (_rotateLeft32((right + key) & 0xFFFFFFFF, 11)) & 0xFFFFFFFF;
      f = _t(f);
      
      right = left ^ f;
      left = temp;
    }

    return (left << 32) | (right & 0xFFFFFFFF);
  }

  List<int> _xor(List<int> a, List<int> b) {
    var length = a.length < b.length ? a.length : b.length;
    var result = <int>[];
    for (var i = 0; i < length; i++) {
      result.add(a[i] ^ b[i]);
    }
    return result;
  }

  int _bytesToInt64(List<int> bytes) {
    if (bytes.length < 8) {
      bytes = List<int>.from(bytes)..addAll(List<int>.filled(8 - bytes.length, 0));
    }
    return (bytes[0] << 56) |
           (bytes[1] << 48) |
           (bytes[2] << 40) |
           (bytes[3] << 32) |
           (bytes[4] << 24) |
           (bytes[5] << 16) |
           (bytes[6] << 8) |
           bytes[7];
  }

  List<int> _int64ToBytes(int value) {
    return [
      (value >> 56) & 0xFF,
      (value >> 48) & 0xFF,
      (value >> 40) & 0xFF,
      (value >> 32) & 0xFF,
      (value >> 24) & 0xFF,
      (value >> 16) & 0xFF,
      (value >> 8) & 0xFF,
      value & 0xFF,
    ];
  }

  @override
  List<int> encrypt(List<int> data, List<int> key, {String mode = 'ECB', List<int>? iv}) {
    if (!validateKey(key)) {
      throw CryptoException('Некорректный ключ. Требуется 256 бит (32 байта)');
    }
    
    var subkeys = _splitKey(key);
    var blockSize = 8;
    var result = <int>[];
    
    // Дополнение PKCS7
    var padLength = blockSize - (data.length % blockSize);
    if (padLength == 0) padLength = blockSize;
    var paddedData = List<int>.from(data);
    for (var i = 0; i < padLength; i++) {
      paddedData.add(padLength);
    }
    
    if (mode == 'ECB') {
      for (var i = 0; i < paddedData.length; i += blockSize) {
        var end = i + blockSize;
        if (end > paddedData.length) end = paddedData.length;
        var blockBytes = paddedData.sublist(i, end);
        if (blockBytes.length < 8) {
          blockBytes = List<int>.from(blockBytes)..addAll(List<int>.filled(8 - blockBytes.length, padLength));
        }
        var block = _bytesToInt64(blockBytes);
        var encryptedBlock = _encryptBlock(block, subkeys);
        result.addAll(_int64ToBytes(encryptedBlock));
      }
    } else if (mode == 'CBC') {
      if (iv == null || iv.length != blockSize) {
        throw CryptoException('Для режима CBC требуется вектор инициализации (8 байт)');
      }
      
      var previousBlock = List<int>.from(iv);
      for (var i = 0; i < paddedData.length; i += blockSize) {
        var end = i + blockSize;
        if (end > paddedData.length) end = paddedData.length;
        var blockBytes = paddedData.sublist(i, end);
        if (blockBytes.length < 8) {
          blockBytes = List<int>.from(blockBytes)..addAll(List<int>.filled(8 - blockBytes.length, padLength));
        }
        var xoredBlock = _xor(blockBytes, previousBlock);
        var encryptedBlock = _encryptBlock(_bytesToInt64(xoredBlock), subkeys);
        var encryptedBytes = _int64ToBytes(encryptedBlock);
        result.addAll(encryptedBytes);
        previousBlock = encryptedBytes;
      }
    } else {
      throw CryptoException('Неподдерживаемый режим: $mode');
    }
    
    return result;
  }

  @override
  List<int> decrypt(List<int> data, List<int> key, {String mode = 'ECB', List<int>? iv}) {
    if (!validateKey(key)) {
      throw CryptoException('Некорректный ключ. Требуется 256 бит (32 байта)');
    }
    
    if (data.length % 8 != 0) {
      throw CryptoException('Данные должны быть кратны 8 байтам');
    }
    
    var subkeys = _splitKey(key);
    var blockSize = 8;
    var result = <int>[];
    
    if (mode == 'ECB') {
      for (var i = 0; i < data.length; i += blockSize) {
        var block = _bytesToInt64(data.sublist(i, i + blockSize));
        var decryptedBlock = _decryptBlock(block, subkeys);
        result.addAll(_int64ToBytes(decryptedBlock));
      }
    } else if (mode == 'CBC') {
      if (iv == null || iv.length != blockSize) {
        throw CryptoException('Для режима CBC требуется вектор инициализации (8 байт)');
      }
      
      var previousBlock = List<int>.from(iv);
      for (var i = 0; i < data.length; i += blockSize) {
        var block = data.sublist(i, i + blockSize);
        var decryptedBlock = _decryptBlock(_bytesToInt64(block), subkeys);
        var decryptedBytes = _int64ToBytes(decryptedBlock);
        var xoredBlock = _xor(decryptedBytes, previousBlock);
        result.addAll(xoredBlock);
        previousBlock = block;
      }
    } else {
      throw CryptoException('Неподдерживаемый режим: $mode');
    }
    
    // Удаление PKCS7 дополнения
    if (result.isNotEmpty) {
      var padLength = result.last;
      if (padLength > 0 && padLength <= blockSize) {
        var padStart = result.length - padLength;
        if (padStart >= 0) {
          result.removeRange(padStart, result.length);
        }
      }
    }
    
    return result;
  }

  @override
  String hash(List<int> data, {int length = 256}) {
    throw CryptoException('Алгоритм "Магма" не поддерживает хэширование');
  }
}