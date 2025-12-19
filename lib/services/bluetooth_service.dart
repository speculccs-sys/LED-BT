import 'dart:async';
import 'dart:typed_data';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:logger/logger.dart';

/// Сервис для работы с Bluetooth BLE LED контроллером
/// Протокол: команды с CRC16 Modbus контрольной суммой
class BluetoothLedService {
  final Logger _logger = Logger();
  
  // UUID сервиса и характеристики (из вашего C# кода)
  static const String serviceUuidPartial = "e026";
  static const String characteristicUuidPartial = "a026";
  
  BluetoothDevice? _connectedDevice;
  BluetoothCharacteristic? _writeCharacteristic;
  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  
  // Callback для обновления статуса подключения
  Function(String)? onStatusUpdate;
  Function(bool)? onConnectionChanged;
  
  // Проверка доступности Bluetooth адаптера
  Future<bool> isBluetoothAvailable() async {
    try {
      return await FlutterBluePlus.isSupported;
    } catch (e) {
      _logger.e('Ошибка проверки Bluetooth: $e');
      return false;
    }
  }
  
  // Проверка включен ли Bluetooth
  Future<bool> isBluetoothOn() async {
    try {
      final state = await FlutterBluePlus.adapterState.first;
      return state == BluetoothAdapterState.on;
    } catch (e) {
      _logger.e('Ошибка проверки состояния Bluetooth: $e');
      return false;
    }
  }
  
  // Сканирование BLE устройств
  Stream<List<ScanResult>> scanDevices({int timeoutSeconds = 7}) {
    final controller = StreamController<List<ScanResult>>();
    final devices = <String, ScanResult>{};
    
    _logger.i('Начинаю сканирование BLE устройств...');
    _updateStatus('Сканирую Bluetooth LE устройства...');
    
    // Слушаем результаты сканирования
    final scanSubscription = FlutterBluePlus.scanResults.listen((results) {
      for (var result in results) {
        devices[result.device.remoteId.toString()] = result;
      }
      controller.add(devices.values.toList());
    });
    
    // Запускаем сканирование
    FlutterBluePlus.startScan(timeout: Duration(seconds: timeoutSeconds));
    
    // Останавливаем после таймаута
    Future.delayed(Duration(seconds: timeoutSeconds), () async {
      await FlutterBluePlus.stopScan();
      await scanSubscription.cancel();
      _logger.i('Сканирование завершено. Найдено ${devices.length} устройств');
      _updateStatus('Найдено ${devices.length} устройств');
      controller.close();
    });
    
    return controller.stream;
  }
  
  // Подключение к устройству
  Future<bool> connectToDevice(BluetoothDevice device) async {
    try {
      _logger.i('Подключаюсь к: ${device.platformName} (${device.remoteId})');
      _updateStatus('Подключаюсь к ${device.platformName}...');
      
      // Отключаем предыдущее устройство если есть
      if (_connectedDevice != null) {
        await disconnect();
      }
      
      _connectedDevice = device;
      
      // Слушаем изменения состояния подключения
      _connectionSubscription = device.connectionState.listen((state) {
        _logger.d('Состояние подключения: $state');
        if (state == BluetoothConnectionState.disconnected) {
          _updateStatus('Отключено');
          onConnectionChanged?.call(false);
        } else if (state == BluetoothConnectionState.connected) {
          _updateStatus('Подключено к ${device.platformName}');
          onConnectionChanged?.call(true);
        }
      });
      
      // Подключаемся
      await device.connect(timeout: Duration(seconds: 15));
      _logger.i('Подключено к ${device.platformName}');
      
      // Небольшая задержка для стабилизации соединения
      await Future.delayed(Duration(milliseconds: 500));
      
      // Получаем сервисы
      _updateStatus('Получаю сервисы...');
      List<BluetoothService> services = await device.discoverServices();
      _logger.i('Найдено ${services.length} сервисов');
      
      // Ищем нужный сервис (содержит "e026")
      BluetoothService? targetService;
      for (var service in services) {
        _logger.d('Сервис: ${service.uuid}');
        if (service.uuid.toString().toLowerCase().contains(serviceUuidPartial)) {
          targetService = service;
          _logger.i('Найден целевой сервис: ${service.uuid}');
          break;
        }
      }
      
      if (targetService == null) {
        _updateStatus('Ошибка: сервис $serviceUuidPartial не найден');
        _logger.e('Сервис $serviceUuidPartial не найден');
        await disconnect();
        return false;
      }
      
      // Ищем характеристику записи (содержит "a026")
      for (var characteristic in targetService.characteristics) {
        _logger.d('Характеристика: ${characteristic.uuid}, свойства: ${characteristic.properties}');
        if (characteristic.uuid.toString().toLowerCase().contains(characteristicUuidPartial)) {
          _writeCharacteristic = characteristic;
          _logger.i('Найдена характеристика записи: ${characteristic.uuid}');
          break;
        }
      }
      
      if (_writeCharacteristic == null) {
        _updateStatus('Ошибка: характеристика $characteristicUuidPartial не найдена');
        _logger.e('Характеристика $characteristicUuidPartial не найдена');
        await disconnect();
        return false;
      }
      
      _updateStatus('Успешно подключено к ${device.platformName}');
      _logger.i('Готово к отправке команд');
      onConnectionChanged?.call(true);
      return true;
      
    } catch (e) {
      _logger.e('Ошибка подключения: $e');
      _updateStatus('Ошибка подключения: $e');
      onConnectionChanged?.call(false);
      return false;
    }
  }
  
  // Отключение от устройства
  Future<void> disconnect() async {
    try {
      if (_connectedDevice != null) {
        _logger.i('Отключаюсь от устройства');
        await _connectionSubscription?.cancel();
        await _connectedDevice!.disconnect();
        _connectedDevice = null;
        _writeCharacteristic = null;
        _updateStatus('Отключено');
        onConnectionChanged?.call(false);
      }
    } catch (e) {
      _logger.e('Ошибка отключения: $e');
    }
  }
  
  // ==================== КОМАНДЫ УПРАВЛЕНИЯ LED ====================
  
  // Включить освещение
  Future<bool> turnOn() async {
    final baseCmd = Uint8List.fromList([0xA0, 0x11, 0x04, 0x01]);
    return await _sendCommand(baseCmd, 'Включение');
  }
  
  // Выключить освещение
  Future<bool> turnOff() async {
    final baseCmd = Uint8List.fromList([0xA0, 0x11, 0x04, 0x00]);
    return await _sendCommand(baseCmd, 'Выключение');
  }
  
  // Установить яркость (0-100)
  Future<bool> setBrightness(int brightness) async {
    if (brightness < 0) brightness = 0;
    if (brightness > 100) brightness = 100;
    
    final baseCmd = Uint8List.fromList([0xA0, 0x13, 0x04, brightness]);
    return await _sendCommand(baseCmd, 'Яркость: $brightness%');
  }
  
  // Установить цвет RGB
  Future<bool> setColor(int red, int green, int blue) async {
    final baseCmd = Uint8List.fromList([0xA0, 0x15, 0x06, red, green, blue]);
    return await _sendCommand(baseCmd, 'Цвет RGB($red, $green, $blue)');
  }
  
  // Установить режим (0-19)
  Future<bool> setMode(int mode) async {
    if (mode < 0) mode = 0;
    if (mode > 19) mode = 19;
    
    final baseCmd = Uint8List.fromList([0xA0, 0x12, 0x04, mode]);
    return await _sendCommand(baseCmd, 'Режим: $mode');
  }
  
  // Включить/выключить микрофон
  Future<bool> setMicrophone(bool enabled) async {
    final value = enabled ? 0x01 : 0x00;
    final baseCmd = Uint8List.fromList([0xA0, 0x20, 0x04, value]);
    return await _sendCommand(baseCmd, 'Микрофон: ${enabled ? "ON" : "OFF"}');
  }
  
  // ==================== ВСПОМОГАТЕЛЬНЫЕ МЕТОДЫ ====================
  
  // Отправка команды через BLE
  Future<bool> _sendCommand(Uint8List baseCmd, String description) async {
    if (_writeCharacteristic == null) {
      _logger.e('Нет подключения к устройству');
      _updateStatus('Ошибка: нет подключения');
      return false;
    }
    
    try {
      // Добавляем CRC16 Modbus
      final command = _appendCrc16(baseCmd);
      
      // Отправляем команду
      await _writeCharacteristic!.write(command, withoutResponse: false);
      
      _logger.i('Команда отправлена: $description');
      _logger.d('Данные: ${_bytesToHex(command)}');
      _updateStatus('✓ $description');
      
      return true;
    } catch (e) {
      _logger.e('Ошибка отправки команды: $e');
      _updateStatus('Ошибка: $e');
      return false;
    }
  }
  
  // Добавление CRC16 Modbus контрольной суммы
  Uint8List _appendCrc16(Uint8List data) {
    final crc = _calculateCrc16Modbus(data);
    final result = Uint8List(data.length + 2);
    result.setRange(0, data.length, data);
    result[data.length] = crc & 0xFF;
    result[data.length + 1] = (crc >> 8) & 0xFF;
    return result;
  }
  
  // Вычисление CRC16 Modbus (точно как в C# коде)
  int _calculateCrc16Modbus(Uint8List data) {
    int crc = 0xFFFF;
    
    for (int i = 0; i < data.length; i++) {
      crc ^= data[i];
      for (int j = 0; j < 8; j++) {
        if ((crc & 0x0001) != 0) {
          crc = ((crc >> 1) ^ 0xA001) & 0xFFFF;
        } else {
          crc = (crc >> 1) & 0xFFFF;
        }
      }
    }
    
    return crc;
  }
  
  // Конвертация байтов в HEX строку для логирования
  String _bytesToHex(Uint8List bytes) {
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase()).join('-');
  }
  
  // Обновление статуса
  void _updateStatus(String status) {
    onStatusUpdate?.call(status);
  }
  
  // Проверка подключения
  bool get isConnected => _connectedDevice != null && _writeCharacteristic != null;
  
  // Получить имя подключенного устройства
  String? get connectedDeviceName => _connectedDevice?.platformName;
  
  // Очистка ресурсов
  void dispose() {
    disconnect();
  }
}
