import '../core/crypto_base.dart';

class GOST28147 implements CryptoAlgorithm {
  @override
  String get name => 'ГОСТ 28147-89';

  @override
  List<int> get supportedKeyLengths => [256];

  @override
  List<String> get supportedModes => ['ECB', 'CBC'];

  final List<List<int>> _sBox = [
    [4, 10, 9, 2, 13, 8, 0, 14, 6, 11, 1, 12, 7, 15, 5, 3],
    [14, 11, 4, 12, 6, 13, 15, 10, 2, 3, 8, 1, 0, 7, 5, 9],
    [5, 8, 1, 13, 10, 3, 4, 2, 14, 15, 12, 7, 6, 0, 9, 11],
    [7, 13, 10, 1, 0, 8, 9, 15, 14, 4, 6, 12, 11, 2, 5, 3],
    [6, 12, 7, 1, 5, 15, 13, 8, 4, 10, 9, 14, 0, 3, 11, 2],
    [4, 11, 10, 0, 7, 2, 1, 13, 3, 6, 8, 5, 9, 12, 15, 14],
    [13, 11, 4, 1, 3, 15, 5, 9, 0, 10, 14, 7, 6, 8, 2, 12],
    [1, 15, 13, 0, 5, 7, 10, 4, 9, 2, 3, 14, 6, 11, 8, 12]
  ];

  @override
  bool validateKey(List<int> key) {
    return key.length == 32;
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

  int _f(int data, int key) {
    var temp = (data + key) & 0xFFFFFFFF;
    
    var result = 0;
    for (var i = 0; i < 8; i++) {
      var nibble = (temp >> (4 * i)) & 0xF;
      var substituted = _sBox[i][nibble];
      result |= substituted << (4 * i);
    }
    
    result = ((result << 11) | (result >> 21)) & 0xFFFFFFFF;
    return result;
  }

  int _encryptBlock(int block, List<int> subkeys) {
    var left = (block >> 32) & 0xFFFFFFFF;
    var right = block & 0xFFFFFFFF;

    for (var round = 0; round < 32; round++) {
      var keyIndex = (round < 24) ? round % 8 : 7 - (round % 8);
      var key = subkeys[keyIndex];
      
      var temp = left;
      left = right ^ _f(left, key);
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
      right = left ^ _f(right, key);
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
    throw CryptoException('ГОСТ 28147-89 не поддерживает хэширование');
  }
}