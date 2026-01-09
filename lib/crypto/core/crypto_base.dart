abstract class CryptoAlgorithm {
  String get name;
  List<int> get supportedKeyLengths;
  List<String> get supportedModes;
  
  bool validateKey(List<int> key);
  List<int> encrypt(List<int> data, List<int> key, {String mode = 'ECB', List<int>? iv});
  List<int> decrypt(List<int> data, List<int> key, {String mode = 'ECB', List<int>? iv});
  String hash(List<int> data, {int length = 256});
}

class CryptoException implements Exception {
  final String message;
  CryptoException(this.message);
  
  @override
  String toString() => 'Ошибка: $message';
}