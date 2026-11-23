import 'dart:convert';
import 'dart:io';

import '../models/com_port_info.dart';

/// Windows COM 口扫描服务（无需额外原生 C++ 插件，直接查询系统设备与注册表）
class SerialPortService {
  static Future<List<ComPortInfo>> listPorts() async {
    final Map<String, ComPortInfo> portMap = {};

    // 1. 先通过注册表获取所有已挂载的串口名（速度极快，几乎不遗漏虚拟串口）
    try {
      final regRes = await Process.run(
        'reg',
        ['query', r'HKLM\HARDWARE\DEVICEMAP\SERIALCOMM'],
        stdoutEncoding: const Utf8Codec(allowMalformed: true),
        stderrEncoding: const Utf8Codec(allowMalformed: true),
      );
      if (regRes.exitCode == 0) {
        final lines = (regRes.stdout as String).split(RegExp(r'\r?\n'));
        final regLine = RegExp(r'REG_SZ\s+(COM\d+)', caseSensitive: false);
        for (final line in lines) {
          final match = regLine.firstMatch(line);
          if (match != null) {
            final name = match.group(1)!.toUpperCase();
            portMap[name] = ComPortInfo(portName: name, description: '');
          }
        }
      }
    } catch (_) {}

    // 2. 通过 PowerShell PnP 设备信息补充友好名称（识别 Proxmark3 / CDC 串口）
    try {
      const psScript = r'''
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8;
Get-CimInstance Win32_PnPEntity -Filter "Name LIKE '%(COM%'" |
  Select-Object Name, Manufacturer, PNPDeviceID |
  ConvertTo-Json -Compress
''';
      final psRes = await Process.run(
        'powershell',
        ['-NoProfile', '-NonInteractive', '-Command', psScript],
        stdoutEncoding: const Utf8Codec(allowMalformed: true),
        stderrEncoding: const Utf8Codec(allowMalformed: true),
      );
      if (psRes.exitCode == 0) {
        final raw = (psRes.stdout as String).trim();
        if (raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          final List<dynamic> items = decoded is List ? decoded : [decoded];
          final comRegex = RegExp(r'\((COM\d+)\)', caseSensitive: false);
          for (final item in items) {
            if (item is! Map) continue;
            final nameStr = (item['Name'] ?? '').toString();
            final pnpId = (item['PNPDeviceID'] ?? '').toString().toUpperCase();
            final m = comRegex.firstMatch(nameStr);
            if (m != null) {
              final port = m.group(1)!.toUpperCase();
              final lower = nameStr.toLowerCase();
              // 与官方 pm3 脚本一致：通过 VID_9AC4&PID_4B8F (Iceman/RRG) 或 VID_2D2D&PID_504D 精准识别
              final isPm3 = pnpId.contains('VID_9AC4&PID_4B8F') ||
                  pnpId.contains('VID_2D2D&PID_504D') ||
                  lower.contains('proxmark') ||
                  lower.contains('iceman') ||
                  lower.contains('usb serial');
              var desc = nameStr.replaceAll(comRegex, '').trim();
              if (pnpId.contains('VID_9AC4&PID_4B8F') ||
                  pnpId.contains('VID_2D2D&PID_504D')) {
                desc = desc.isEmpty ? 'Proxmark3' : 'Proxmark3 ($desc)';
              }
              portMap[port] = ComPortInfo(
                portName: port,
                description: desc,
                isProxmarkCandidate: isPm3,
              );
            }
          }
        }
      }
    } catch (_) {}

    final list = portMap.values.toList();
    list.sort((a, b) {
      if (a.isProxmarkCandidate != b.isProxmarkCandidate) {
        return a.isProxmarkCandidate ? -1 : 1;
      }
      final numA = int.tryParse(a.portName.replaceAll(RegExp(r'\D'), '')) ?? 0;
      final numB = int.tryParse(b.portName.replaceAll(RegExp(r'\D'), '')) ?? 0;
      return numA.compareTo(numB);
    });
    return list;
  }
}
