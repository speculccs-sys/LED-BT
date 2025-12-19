import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'services/bluetooth_service.dart';
import 'dart:async';

void main() {
  runApp(const LedControlApp());
}

class LedControlApp extends StatelessWidget {
  const LedControlApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LED Control Hub',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        primaryColor: Colors.blue,
        scaffoldBackgroundColor: const Color(0xFF121212),
        cardTheme: const CardThemeData(
          color: Color(0xFF1E1E1E),
          elevation: 4,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1E1E1E),
          elevation: 0,
        ),
        sliderTheme: SliderThemeData(
          activeTrackColor: Colors.blue,
          inactiveTrackColor: Colors.blue.withValues(alpha: 0.3),
          thumbColor: Colors.blue,
          overlayColor: Colors.blue.withValues(alpha: 0.2),
        ),
      ),
      home: const LedControlScreen(),
    );
  }
}

class LedControlScreen extends StatefulWidget {
  const LedControlScreen({super.key});

  @override
  State<LedControlScreen> createState() => _LedControlScreenState();
}

class _LedControlScreenState extends State<LedControlScreen> {
  final BluetoothLedService _bleService = BluetoothLedService();
  final List<ScanResult> _devices = [];
  final List<String> _statusLog = [];
  
  bool _isScanning = false;
  bool _isConnected = false;
  double _brightness = 50;
  Color _selectedColor = Colors.white;
  int _selectedMode = 0;
  bool _microphoneActive = false;
  
  // Режимы освещения (из C# кода)
  final List<String> _modes = [
    'Постоянный свет',
    'Мигание',
    'Затухание',
    'Радуга',
    'Градиент',
    'Стробоскоп',
    'Дыхание',
    'Огонь',
    'Волны',
    'Звёзды',
    'Пульс',
    'Бегущие огни',
    'Цветовая волна',
    'Диско',
    'Расслабление',
    'Рождество',
    'Хэллоуин',
    'Романтика',
    'Пати',
    'Кастом',
  ];
  
  @override
  void initState() {
    super.initState();
    _initBluetooth();
    
    // Настраиваем callback'и для обновления UI
    _bleService.onStatusUpdate = (status) {
      setState(() {
        _statusLog.insert(0, '${DateTime.now().toString().substring(11, 19)} | $status');
        if (_statusLog.length > 50) _statusLog.removeLast();
      });
    };
    
    _bleService.onConnectionChanged = (connected) {
      setState(() {
        _isConnected = connected;
      });
    };
  }
  
  Future<void> _initBluetooth() async {
    // Проверяем доступность Bluetooth
    final available = await _bleService.isBluetoothAvailable();
    if (!available) {
      _addLog('Bluetooth недоступен на этом устройстве');
      return;
    }
    
    // Запрашиваем разрешения
    await _requestPermissions();
  }
  
  Future<void> _requestPermissions() async {
    if (kIsWeb) {
      _addLog('Web платформа: разрешения не требуются');
      return;
    }
    
    // Разрешения будут запрошены системой при первом использовании
    _addLog('Bluetooth разрешения будут запрошены при сканировании');
  }
  
  void _addLog(String message) {
    setState(() {
      _statusLog.insert(0, '${DateTime.now().toString().substring(11, 19)} | $message');
      if (_statusLog.length > 50) _statusLog.removeLast();
    });
  }
  
  // Сканирование устройств
  Future<void> _scanDevices() async {
    if (_isScanning) return;
    
    setState(() {
      _isScanning = true;
      _devices.clear();
    });
    
    _bleService.scanDevices(timeoutSeconds: 7).listen((devices) {
      setState(() {
        _devices.clear();
        _devices.addAll(devices);
      });
    }, onDone: () {
      setState(() {
        _isScanning = false;
      });
    });
  }
  
  // Подключение к устройству
  Future<void> _connectToDevice(BluetoothDevice device) async {
    final success = await _bleService.connectToDevice(device);
    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Подключено к ${device.platformName}'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }
  
  // Отключение
  Future<void> _disconnect() async {
    await _bleService.disconnect();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Отключено'),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }
  
  // Включить освещение
  Future<void> _turnOn() async {
    await _bleService.turnOn();
  }
  
  // Выключить освещение
  Future<void> _turnOff() async {
    await _bleService.turnOff();
  }
  
  // Изменить яркость
  Future<void> _changeBrightness(double value) async {
    setState(() {
      _brightness = value;
    });
    await _bleService.setBrightness(value.toInt());
  }
  
  // Изменить цвет
  Future<void> _changeColor(Color color) async {
    setState(() {
      _selectedColor = color;
    });
    await _bleService.setColor(
      (color.r * 255.0).round() & 0xff,
      (color.g * 255.0).round() & 0xff,
      (color.b * 255.0).round() & 0xff,
    );
  }
  
  // Показать выбор цвета
  void _showColorPicker() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Выбор цвета RGB'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: _selectedColor,
            onColorChanged: _changeColor,
            pickerAreaHeightPercent: 0.8,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Закрыть'),
          ),
        ],
      ),
    );
  }
  
  // Изменить режим
  Future<void> _changeMode(int? mode) async {
    if (mode == null) return;
    setState(() {
      _selectedMode = mode;
    });
    await _bleService.setMode(mode);
  }
  
  // Переключить микрофон
  Future<void> _toggleMicrophone() async {
    setState(() {
      _microphoneActive = !_microphoneActive;
    });
    await _bleService.setMicrophone(_microphoneActive);
  }
  
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('LED Control Hub'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(_isConnected ? Icons.bluetooth_connected : Icons.bluetooth_disabled),
            onPressed: _isConnected ? _disconnect : null,
            color: _isConnected ? Colors.green : Colors.grey,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Секция сканирования устройств
              _buildScanSection(),
              
              const SizedBox(height: 16),
              
              // Кнопки управления питанием
              if (_isConnected) ...[
                _buildPowerButtons(),
                
                const SizedBox(height: 16),
                
                // Слайдер яркости
                _buildBrightnessSlider(),
                
                const SizedBox(height: 16),
                
                // Выбор цвета
                _buildColorPicker(),
                
                const SizedBox(height: 16),
                
                // Выбор режима
                _buildModeSelector(),
                
                const SizedBox(height: 16),
                
                // Кнопка микрофона
                _buildMicrophoneButton(),
                
                const SizedBox(height: 16),
              ],
              
              // Лог статуса
              _buildStatusLog(),
            ],
          ),
        ),
      ),
    );
  }
  
  // Секция сканирования
  Widget _buildScanSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isScanning ? null : _scanDevices,
                    icon: _isScanning
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.bluetooth_searching),
                    label: Text(_isScanning ? 'Сканирую...' : 'Сканировать'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
            
            if (_devices.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Найденные устройства:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              ...(_devices.map((result) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.bluetooth, color: Colors.blue),
                    title: Text(
                      result.device.platformName.isEmpty
                          ? 'Неизвестное устройство'
                          : result.device.platformName,
                    ),
                    subtitle: Text(result.device.remoteId.toString()),
                    trailing: Text('${result.rssi} dBm'),
                    onTap: () => _connectToDevice(result.device),
                  ))),
            ],
          ],
        ),
      ),
    );
  }
  
  // Кнопки ВКЛ/ВЫКЛ
  Widget _buildPowerButtons() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _turnOn,
                icon: const Icon(Icons.power_settings_new),
                label: const Text('ВКЛ'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _turnOff,
                icon: const Icon(Icons.power_off),
                label: const Text('ВЫКЛ'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
  
  // Слайдер яркости
  Widget _buildBrightnessSlider() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Яркость',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                Text(
                  '${_brightness.toInt()}%',
                  style: const TextStyle(fontSize: 16, color: Colors.blue),
                ),
              ],
            ),
            Slider(
              value: _brightness,
              min: 0,
              max: 100,
              divisions: 100,
              onChanged: _changeBrightness,
            ),
          ],
        ),
      ),
    );
  }
  
  // Выбор цвета
  Widget _buildColorPicker() {
    return Card(
      child: InkWell(
        onTap: _showColorPicker,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.palette, color: Colors.blue),
              const SizedBox(width: 12),
              const Text(
                'Выбор цвета RGB',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              const Spacer(),
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _selectedColor,
                  border: Border.all(color: Colors.white, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  // Выбор режима
  Widget _buildModeSelector() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Режим освещения',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 12),
            DropdownButton<int>(
              value: _selectedMode,
              isExpanded: true,
              items: List.generate(
                _modes.length,
                (index) => DropdownMenuItem(
                  value: index,
                  child: Text(_modes[index]),
                ),
              ),
              onChanged: _changeMode,
            ),
          ],
        ),
      ),
    );
  }
  
  // Кнопка микрофона
  Widget _buildMicrophoneButton() {
    return Card(
      child: InkWell(
        onTap: _toggleMicrophone,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                _microphoneActive ? Icons.mic : Icons.mic_off,
                color: _microphoneActive ? Colors.green : Colors.grey,
              ),
              const SizedBox(width: 12),
              Text(
                'Микрофон (звукореактивность)',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: _microphoneActive ? Colors.green : Colors.white,
                ),
              ),
              const Spacer(),
              Switch(
                value: _microphoneActive,
                onChanged: (_) => _toggleMicrophone(),
                activeTrackColor: Colors.green,
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  // Лог статуса
  Widget _buildStatusLog() {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.article, color: Colors.blue),
                SizedBox(width: 12),
                Text(
                  'Лог событий',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
          ),
          Container(
            height: 200,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ListView.builder(
              itemCount: _statusLog.length,
              itemBuilder: (context, index) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  _statusLog[index],
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
  
  @override
  void dispose() {
    _bleService.dispose();
    super.dispose();
  }
}
