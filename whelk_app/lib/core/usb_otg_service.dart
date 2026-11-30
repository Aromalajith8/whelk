import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class UsbDeviceInfo {
  final int deviceId;
  final String deviceName;
  final String vidPid;
  final String displayName;
  final bool hasPermission;
  final int? activeFd;

  UsbDeviceInfo({
    required this.deviceId,
    required this.deviceName,
    required this.vidPid,
    required this.displayName,
    required this.hasPermission,
    this.activeFd,
  });

  factory UsbDeviceInfo.fromMap(Map map) {
    return UsbDeviceInfo(
      deviceId: map['deviceId'] as int,
      deviceName: (map['deviceName'] ?? '') as String,
      vidPid: (map['vidPid'] ?? '0000:0000') as String,
      displayName: (map['displayName'] ?? 'Unknown USB Device') as String,
      hasPermission: (map['hasPermission'] ?? false) as bool,
      activeFd: map['activeFd'] as int?,
    );
  }
}

class UsbOtgService extends ChangeNotifier {
  static const _channel = MethodChannel('dev.whelk/usb');

  List<UsbDeviceInfo> devices = [];
  String status = 'No USB OTG adapter connected.';

  UsbDeviceInfo? get activeDevice {
    for (final d in devices) {
      if (d.activeFd != null) return d;
    }
    return null;
  }

  Future<void> refresh() async {
    try {
      final List raw = await _channel.invokeMethod('listDevices');
      final List<UsbDeviceInfo> parsed = [];
      for (final item in raw) {
        if (item is Map) {
          parsed.add(UsbDeviceInfo.fromMap(item));
        }
      }
      devices = parsed;

      if (devices.isEmpty) {
        status = 'No USB OTG devices detected.';
      } else if (activeDevice != null) {
        status = 'Attached: ${activeDevice!.vidPid} (FD=${activeDevice!.activeFd})';
      } else {
        status = 'Found ${devices.length} USB device(s). Tap to grab FD.';
      }
    } catch (e) {
      status = 'USB error: $e';
    }
    notifyListeners();
  }

  Future<void> connect(int deviceId) async {
    try {
      final int fd = await _channel.invokeMethod('requestAndOpen', {'deviceId': deviceId});
      status = fd >= 0 ? 'Grabbed FD=$fd (Ready for QEMU)' : 'Failed to open USB device.';
      await refresh();
    } catch (e) {
      status = 'Permission/Open error: $e';
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    await _channel.invokeMethod('closeDevice');
    status = 'Released USB File Descriptor.';
    await refresh();
  }
}