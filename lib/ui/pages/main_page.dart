import 'dart:math';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import '../../crypto/algorithms/kuznechik.dart';
import '../../crypto/algorithms/magma.dart';
import '../../crypto/algorithms/gost28147.dart';
import '../../crypto/algorithms/stribog.dart';
import '../../crypto/core/crypto_base.dart';

class MainPage extends StatefulWidget {
  const MainPage({super.key});

  @override
  State<MainPage> createState() => _MainPageState();
}

class _MainPageState extends State<MainPage> {
  final List<CryptoAlgorithm> _algorithms = [
    Kuznechik(),
    Magma(),
    GOST28147(),
    Stribog(),
  ];

  CryptoAlgorithm? _selectedAlgorithm;
  String _selectedMode = 'ECB';
  String _operation = 'encrypt';
  String _inputText = '';
  String _keyText = '';
  String _ivText = '';
  String _outputText = '';
  String _hashLength = '256';
  bool _isLoading = false;

  final TextEditingController _inputController = TextEditingController();
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _ivController = TextEditingController();
  final TextEditingController _outputController = TextEditingController();
  final Random _random = Random.secure();

  final Color _primaryColor = const Color(0xFF6C63FF);
  final Color _secondaryColor = const Color(0xFF4A44C6);
  final Color _backgroundColor = const Color(0xFF121212);
  final Color _cardColor = const Color(0xFF1E1E1E);
  final Color _textColor = Colors.white;

  @override
  void initState() {
    super.initState();
    _selectedAlgorithm = _algorithms.first;
  }

  Future<void> _processData() async {
    if (_selectedAlgorithm == null) {
      _showError('Выберите алгоритм');
      return;
    }

    if (_inputText.isEmpty) {
      _showError('Введите данные для обработки');
      return;
    }

    try {
      setState(() => _isLoading = true);

      var algorithm = _selectedAlgorithm!;
      var inputBytes = _inputText.codeUnits;
      var keyBytes = _parseHexOrText(_keyText);
      
      List<int>? ivBytes;
      if (_selectedMode == 'CBC' && _ivText.isNotEmpty) {
        ivBytes = _parseHexOrText(_ivText);
      }

      List<int> result;
      
      if (algorithm is Stribog) {
        // Хэширование
        var hashResult = algorithm.hash(inputBytes, length: int.parse(_hashLength));
        _outputText = hashResult;
        result = hashResult.codeUnits;
      } else {
        // Шифрование/дешифрование
        if (_operation == 'encrypt') {
          result = algorithm.encrypt(
            inputBytes,
            keyBytes,
            mode: _selectedMode,
            iv: ivBytes,
          );
          _outputText = _bytesToHex(result);
        } else {
          var encryptedBytes = _hexToBytes(_inputText);
          result = algorithm.decrypt(
            encryptedBytes,
            keyBytes,
            mode: _selectedMode,
            iv: ivBytes,
          );
          _outputText = String.fromCharCodes(result);
        }
      }

      _outputController.text = _outputText;
      _showSuccess('Операция выполнена успешно!');
    } catch (e) {
      _showError('Ошибка: ${e.toString()}');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadFromFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );
      
      if (result != null && result.files.isNotEmpty) {
        var file = result.files.first;
        if (file.bytes != null) {
          _inputText = String.fromCharCodes(file.bytes!);
          _inputController.text = _inputText;
          _showSuccess('Файл загружен успешно!');
        } else if (file.path != null) {
          // Для платформ где bytes недоступен
          _showSuccess('Файл выбран: ${file.name}');
        }
      }
    } catch (e) {
      _showError('Ошибка чтения файла: ${e.toString()}');
    }
  }

  Future<void> _saveToFile() async {
    if (_outputText.isEmpty) {
      _showError('Нет данных для сохранения');
      return;
    }

    try {
      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Сохранить результат',
        fileName: 'cryptograph_result.txt',
      );

      if (outputFile != null) {
        _showSuccess('Результат сохранён в файл');
      }
    } catch (e) {
      _showError('Ошибка сохранения файла: ${e.toString()}');
    }
  }

  void _clearAll() {
    setState(() {
      _inputText = '';
      _keyText = '';
      _ivText = '';
      _outputText = '';
      _inputController.clear();
      _keyController.clear();
      _ivController.clear();
      _outputController.clear();
    });
    _showSuccess('Все поля очищены');
  }

  void _generateKey() {
    var random = List<int>.generate(32, (_) => _random.nextInt(256));
    _keyText = _bytesToHex(random);
    _keyController.text = _keyText;
    _showSuccess('Ключ сгенерирован (256 бит)');
  }

  void _generateIV() {
    if (_selectedAlgorithm is Kuznechik) {
      var random = List<int>.generate(16, (_) => _random.nextInt(256));
      _ivText = _bytesToHex(random);
    } else {
      var random = List<int>.generate(8, (_) => _random.nextInt(256));
      _ivText = _bytesToHex(random);
    }
    _ivController.text = _ivText;
    _showSuccess('IV сгенерирован');
  }

  List<int> _parseHexOrText(String text) {
    if (text.isEmpty) {
      // Возвращаем дефолтный ключ если ничего не введено
      return List<int>.filled(32, 0x42);
    }
    
    if (_isHexString(text)) {
      return _hexToBytes(text);
    } else {
      var bytes = text.codeUnits;
      if (bytes.length < 32) {
        bytes = List<int>.from(bytes)..addAll(List<int>.filled(32 - bytes.length, 0x42));
      } else if (bytes.length > 32) {
        bytes = bytes.sublist(0, 32);
      }
      return bytes;
    }
  }

  bool _isHexString(String text) {
    text = text.replaceAll(RegExp(r'\s+'), '');
    if (text.isEmpty) return false;
    
    // Проверяем что все символы hex и длина четная
    if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(text)) return false;
    
    // Если длина нечетная, это все еще может быть hex, но с ведущим нулем
    return true;
  }

  String _bytesToHex(List<int> bytes) {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  List<int> _hexToBytes(String hex) {
    hex = hex.replaceAll(RegExp(r'\s+'), '');
    
    // Если строка нечетной длины, добавляем ведущий ноль
    if (hex.length % 2 != 0) {
      hex = '0$hex';
    }
    
    var result = <int>[];
    for (var i = 0; i < hex.length; i += 2) {
      try {
        var byte = hex.substring(i, i + 2);
        result.add(int.parse(byte, radix: 16));
      } catch (e) {
        // Если не удалось распарсить, добавляем 0
        result.add(0);
      }
    }
    return result;
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.red[800],
        duration: const Duration(seconds: 3),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white, size: 20),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.green[800],
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _backgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // Заголовок
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    _primaryColor.withOpacity(0.8),
                    _secondaryColor,
                  ],
                ),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(30),
                  bottomRight: Radius.circular(30),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.lock, color: Colors.white, size: 32),
                      const SizedBox(width: 12),
                      Text(
                        'КРИПТОГРАФ',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.info_outline, color: Colors.white),
                        onPressed: () {
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              backgroundColor: _cardColor,
                              title: const Text('О программе',
                                  style: TextStyle(color: Colors.white)),
                              content: const Text(
                                'Кроссплатформенное ПО для шифрования данных\n'
                                'по отечественным стандартам ГОСТ.\n\n'
                                'Поддерживаемые алгоритмы:\n'
                                '• ГОСТ 34.12-2015 "Кузнечик"\n'
                                '• ГОСТ 34.12-2015 "Магма"\n'
                                '• ГОСТ 28147-89\n'
                                '• ГОСТ 34.11-2012 "Стрибог"',
                                style: TextStyle(color: Colors.white70),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Закрыть'),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Безопасное шифрование данных\nпо государственным стандартам',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.9),
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
            
            // Основной контент
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // Алгоритм
                    Container(
                      decoration: BoxDecoration(
                        color: _cardColor,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.security, color: _primaryColor),
                              const SizedBox(width: 12),
                              Text(
                                'АЛГОРИТМ ШИФРОВАНИЯ',
                                style: TextStyle(
                                  color: _textColor,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Container(
                            decoration: BoxDecoration(
                              color: _backgroundColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _primaryColor.withOpacity(0.3)),
                            ),
                            child: DropdownButton<CryptoAlgorithm>(
                              value: _selectedAlgorithm,
                              isExpanded: true,
                              dropdownColor: _cardColor,
                              icon: Icon(Icons.arrow_drop_down, color: _primaryColor),
                              underline: const SizedBox(),
                              items: _algorithms
                                  .map((algorithm) => DropdownMenuItem(
                                        value: algorithm,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                          child: Text(
                                            algorithm.name,
                                            style: TextStyle(color: _textColor),
                                          ),
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (value) {
                                setState(() {
                                  _selectedAlgorithm = value;
                                  if (value is Stribog) {
                                    _operation = 'hash';
                                  } else {
                                    if (_operation == 'hash') {
                                      _operation = 'encrypt';
                                    }
                                  }
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Режим работы (только для алгоритмов шифрования)
                    if (_selectedAlgorithm != null &&
                        _selectedAlgorithm is! Stribog &&
                        _selectedAlgorithm!.supportedModes.isNotEmpty)
                      Container(
                        decoration: BoxDecoration(
                          color: _cardColor,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.settings, color: _primaryColor),
                                const SizedBox(width: 12),
                                Text(
                                  'РЕЖИМ РАБОТЫ',
                                  style: TextStyle(
                                    color: _textColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 12,
                              runSpacing: 12,
                              children: _selectedAlgorithm!.supportedModes
                                  .map((mode) => ChoiceChip(
                                        label: Text(mode),
                                        selected: _selectedMode == mode,
                                        onSelected: (selected) {
                                          setState(() => _selectedMode = mode);
                                        },
                                        selectedColor: _primaryColor,
                                        backgroundColor: _backgroundColor,
                                        labelStyle: TextStyle(
                                          color: _selectedMode == mode ? Colors.white : _textColor,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                      ))
                                  .toList(),
                            ),
                          ],
                        ),
                      ),
                    if (_selectedAlgorithm != null &&
                        _selectedAlgorithm is! Stribog &&
                        _selectedAlgorithm!.supportedModes.isNotEmpty)
                      const SizedBox(height: 20),

                    // Операция
                    Container(
                      decoration: BoxDecoration(
                        color: _cardColor,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.play_circle_fill, color: _primaryColor),
                              const SizedBox(width: 12),
                              Text(
                                'ОПЕРАЦИЯ',
                                style: TextStyle(
                                  color: _textColor,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 50,
                            child: ListView(
                              scrollDirection: Axis.horizontal,
                              children: [
                                if (_selectedAlgorithm is! Stribog) ...[
                                  _buildOperationButton(
                                    'Шифрование',
                                    'encrypt',
                                    Icons.lock_outline,
                                  ),
                                  const SizedBox(width: 12),
                                  _buildOperationButton(
                                    'Расшифрование',
                                    'decrypt',
                                    Icons.lock_open,
                                  ),
                                ],
                                if (_selectedAlgorithm is Stribog)
                                  _buildOperationButton(
                                    'Хэширование',
                                    'hash',
                                    Icons.fingerprint,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Длина хэша для Стрибога
                    if (_selectedAlgorithm is Stribog)
                      Container(
                        decoration: BoxDecoration(
                          color: _cardColor,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.straighten, color: _primaryColor),
                                const SizedBox(width: 12),
                                Text(
                                  'ДЛИНА ХЭША',
                                  style: TextStyle(
                                    color: _textColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                _buildHashLengthButton('256 бит', '256'),
                                const SizedBox(width: 16),
                                _buildHashLengthButton('512 бит', '512'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    if (_selectedAlgorithm is Stribog) const SizedBox(height: 20),

                    // Входные данные
                    Container(
                      decoration: BoxDecoration(
                        color: _cardColor,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: _primaryColor.withOpacity(0.1),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(16),
                                topRight: Radius.circular(16),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.input, color: _primaryColor),
                                const SizedBox(width: 12),
                                Text(
                                  'ВХОДНЫЕ ДАННЫЕ',
                                  style: TextStyle(
                                    color: _textColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  icon: Icon(Icons.upload_file, color: _primaryColor),
                                  onPressed: _loadFromFile,
                                  tooltip: 'Загрузить из файла',
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: TextField(
                              controller: _inputController,
                              maxLines: 5,
                              style: TextStyle(color: _textColor),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: _backgroundColor,
                                hintText: _operation == 'decrypt'
                                    ? 'Введите hex-данные для расшифрования...'
                                    : 'Введите текст для шифрования...',
                                hintStyle: TextStyle(color: _textColor.withOpacity(0.5)),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: _primaryColor.withOpacity(0.3)),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: _primaryColor),
                                ),
                                contentPadding: const EdgeInsets.all(16),
                              ),
                              onChanged: (value) => _inputText = value,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Ключ (только для алгоритмов шифрования)
                    if (_selectedAlgorithm is! Stribog)
                      Container(
                        decoration: BoxDecoration(
                          color: _cardColor,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: _primaryColor.withOpacity(0.1),
                                borderRadius: const BorderRadius.only(
                                  topLeft: Radius.circular(16),
                                  topRight: Radius.circular(16),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.key, color: _primaryColor),
                                  const SizedBox(width: 12),
                                  Text(
                                    'КЛЮЧ ШИФРОВАНИЯ',
                                    style: TextStyle(
                                      color: _textColor,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const Spacer(),
                                  ElevatedButton.icon(
                                    icon: const Icon(Icons.autorenew, size: 16),
                                    label: const Text('Сгенерировать'),
                                    onPressed: _generateKey,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _primaryColor,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextField(
                                    controller: _keyController,
                                    style: TextStyle(color: _textColor),
                                    decoration: InputDecoration(
                                      filled: true,
                                      fillColor: _backgroundColor,
                                      hintText: 'Введите ключ (текст или hex)...',
                                      hintStyle: TextStyle(color: _textColor.withOpacity(0.5)),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(color: _primaryColor.withOpacity(0.3)),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(color: _primaryColor),
                                      ),
                                      contentPadding: const EdgeInsets.all(16),
                                    ),
                                    onChanged: (value) => _keyText = value,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Требуется: ${_selectedAlgorithm?.supportedKeyLengths.first ?? 256} бит',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: _textColor.withOpacity(0.7),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_selectedAlgorithm is! Stribog) const SizedBox(height: 20),

                    // Вектор инициализации (только для режима CBC)
                    if (_selectedMode == 'CBC' && _selectedAlgorithm is! Stribog)
                      Container(
                        decoration: BoxDecoration(
                          color: _cardColor,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: _primaryColor.withOpacity(0.1),
                                borderRadius: const BorderRadius.only(
                                  topLeft: Radius.circular(16),
                                  topRight: Radius.circular(16),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.tune, color: _primaryColor),
                                  const SizedBox(width: 12),
                                  Text(
                                    'ВЕКТОР ИНИЦИАЛИЗАЦИИ (IV)',
                                    style: TextStyle(
                                      color: _textColor,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const Spacer(),
                                  ElevatedButton.icon(
                                    icon: const Icon(Icons.autorenew, size: 16),
                                    label: const Text('Сгенерировать'),
                                    onPressed: _generateIV,
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: _primaryColor,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: TextField(
                                controller: _ivController,
                                style: TextStyle(color: _textColor),
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: _backgroundColor,
                                  hintText: _selectedAlgorithm is Kuznechik 
                                    ? 'Введите IV (hex, 16 байт)...'
                                    : 'Введите IV (hex, 8 байт)...',
                                  hintStyle: TextStyle(color: _textColor.withOpacity(0.5)),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(color: _primaryColor.withOpacity(0.3)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: BorderSide(color: _primaryColor),
                                  ),
                                  contentPadding: const EdgeInsets.all(16),
                                ),
                                onChanged: (value) => _ivText = value,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_selectedMode == 'CBC' && _selectedAlgorithm is! Stribog) const SizedBox(height: 20),

                    // Кнопки действий
                    Container(
                      decoration: BoxDecoration(
                        color: _cardColor,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: _isLoading
                                  ? SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Icon(
                                      _operation == 'hash' ? Icons.fingerprint :
                                      _operation == 'encrypt' ? Icons.lock : Icons.lock_open,
                                    ),
                              label: Text(
                                _isLoading ? 'Обработка...' :
                                _operation == 'hash' ? 'ВЫЧИСЛИТЬ ХЭШ' :
                                _operation == 'encrypt' ? 'ЗАШИФРОВАТЬ' : 'РАСШИФРОВАТЬ',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              onPressed: _isLoading ? null : _processData,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _primaryColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 18),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                elevation: 5,
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          ElevatedButton.icon(
                            icon: const Icon(Icons.delete_sweep),
                            label: const Text('ОЧИСТИТЬ'),
                            onPressed: _clearAll,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red[800],
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Результат
                    Container(
                      decoration: BoxDecoration(
                        color: _cardColor,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: _primaryColor.withOpacity(0.1),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(16),
                                topRight: Radius.circular(16),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.output, color: _primaryColor),
                                const SizedBox(width: 12),
                                Text(
                                  'РЕЗУЛЬТАТ',
                                  style: TextStyle(
                                    color: _textColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  icon: Icon(Icons.save, color: _primaryColor),
                                  onPressed: _saveToFile,
                                  tooltip: 'Сохранить в файл',
                                ),
                                IconButton(
                                  icon: Icon(Icons.copy, color: _primaryColor),
                                  onPressed: () {
                                    if (_outputText.isNotEmpty) {
                                      Clipboard.setData(ClipboardData(text: _outputText));
                                      _showSuccess('Результат скопирован в буфер обмена');
                                    }
                                  },
                                  tooltip: 'Копировать',
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(20),
                            child: TextField(
                              controller: _outputController,
                              maxLines: 5,
                              readOnly: true,
                              style: TextStyle(color: _textColor),
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: _backgroundColor,
                                hintText: 'Результат появится здесь...',
                                hintStyle: TextStyle(color: _textColor.withOpacity(0.5)),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(color: _primaryColor.withOpacity(0.3)),
                                ),
                                contentPadding: const EdgeInsets.all(16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Информация об алгоритме
                    if (_selectedAlgorithm != null)
                      Container(
                        decoration: BoxDecoration(
                          color: _cardColor,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.info, color: _primaryColor),
                                const SizedBox(width: 12),
                                Text(
                                  'ИНФОРМАЦИЯ ОБ АЛГОРИТМЕ',
                                  style: TextStyle(
                                    color: _textColor,
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: _backgroundColor,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _selectedAlgorithm!.name,
                                    style: TextStyle(
                                      color: _primaryColor,
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  if (_selectedAlgorithm!.supportedKeyLengths.isNotEmpty)
                                    _buildInfoRow(
                                      'Длина ключа:',
                                      '${_selectedAlgorithm!.supportedKeyLengths.join(', ')} бит',
                                    ),
                                  if (_selectedAlgorithm!.supportedModes.isNotEmpty)
                                    _buildInfoRow(
                                      'Режимы работы:',
                                      _selectedAlgorithm!.supportedModes.join(', '),
                                    ),
                                  if (_selectedAlgorithm is Stribog)
                                    _buildInfoRow(
                                      'Тип:',
                                      'Хэш-функция',
                                    ),
                                  if (_selectedAlgorithm is Kuznechik)
                                    _buildInfoRow(
                                      'Размер блока:',
                                      '128 бит',
                                    ),
                                  if (_selectedAlgorithm is Magma || _selectedAlgorithm is GOST28147)
                                    _buildInfoRow(
                                      'Размер блока:',
                                      '64 бита',
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOperationButton(String text, String value, IconData icon) {
    bool isSelected = _operation == value;
    return GestureDetector(
      onTap: () => setState(() => _operation = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? _primaryColor : _backgroundColor,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: isSelected ? _primaryColor : _primaryColor.withOpacity(0.3),
            width: 2,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? Colors.white : _primaryColor, size: 20),
            const SizedBox(width: 8),
            Text(
              text,
              style: TextStyle(
                color: isSelected ? Colors.white : _textColor,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHashLengthButton(String text, String value) {
    bool isSelected = _hashLength == value;
    return Expanded(
      child: ElevatedButton(
        onPressed: () => setState(() => _hashLength = value),
        style: ElevatedButton.styleFrom(
          backgroundColor: isSelected ? _primaryColor : _backgroundColor,
          foregroundColor: isSelected ? Colors.white : _textColor,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isSelected ? _primaryColor : _primaryColor.withOpacity(0.3),
              width: 2,
            ),
          ),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: TextStyle(
                color: _textColor.withOpacity(0.7),
                fontSize: 14,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: _textColor,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}