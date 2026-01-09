class HexUtils {
  static String bytesToHex(List<int> bytes) {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static List<int> hexToBytes(String hex) {
    hex = hex.replaceAll(RegExp(r'\s+'), '');
    var result = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      var byte = hex.substring(i, i + 2);
      result.add(int.parse(byte, radix: 16));
    }
    return result;
  }

  static bool isHexString(String text) {
    return RegExp(r'^[0-9a-fA-F]+$').hasMatch(text);
  }

  static String formatHex(String hex, {int groupSize = 8}) {
    var result = '';
    for (var i = 0; i < hex.length; i += groupSize) {
      var end = i + groupSize;
      if (end > hex.length) end = hex.length;
      result += hex.substring(i, end);
      if (end < hex.length) result += ' ';
    }
    return result;
  }
}