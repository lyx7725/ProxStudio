import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import 'panel_card.dart';

/// 设备连接模块面板（客户端路径配置已统一移至“设置”页）
class ConnectionCard extends StatefulWidget {
  const ConnectionCard({super.key});

  @override
  State<ConnectionCard> createState() => _ConnectionCardState();
}

class _ConnectionCardState extends State<ConnectionCard> {
  bool _prevConnected = false;
  Color? _pulseBorder;
  Timer? _pulseTimer;

  @override
  void dispose() {
    _pulseTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);

    if (pm3.isConnected != _prevConnected) {
      _prevConnected = pm3.isConnected;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _pulseBorder = pm3.isConnected ? p.success : p.error;
        });
        _pulseTimer?.cancel();
        _pulseTimer = Timer(const Duration(milliseconds: 500), () {
          if (mounted) {
            setState(() => _pulseBorder = null);
          }
        });
      });
    }

    final ledColor = pm3.isConnected
        ? p.success
        : (pm3.isConnecting ? p.amber : p.unread);
    final statusText = pm3.isConnected
        ? '已连接 (${pm3.connectedPort})'
        : (pm3.isConnecting ? '连接中...' : '未连接');

    return PanelCard(
      title: '设备连接',
      padding: const EdgeInsets.all(12),
      borderOverride: _pulseBorder,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LedSquare(color: ledColor, size: 7),
          const SizedBox(width: 8),
          Text(
            statusText,
            style: TextStyle(
              fontFamily: kMonoFont,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: pm3.isConnected ? p.success : p.textMuted,
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue:
                      pm3.ports.any((e) => e.portName == pm3.selectedPort)
                          ? pm3.selectedPort
                          : null,
                  dropdownColor: p.panelRaised,
                  decoration: const InputDecoration(
                    labelText: 'COM 端口',
                    hintText: '未检测到串口',
                  ),
                  items: pm3.ports
                      .map(
                        (port) => DropdownMenuItem<String>(
                          value: port.portName,
                          child: Text(
                            port.displayLabel,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: pm3.isConnected || pm3.isConnecting
                      ? null
                      : (v) => pm3.selectPort(v),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  minimumSize: const Size(38, 38),
                ),
                onPressed: pm3.isScanningPorts || pm3.isConnected
                    ? null
                    : () => pm3.refreshPorts(),
                child: pm3.isScanningPorts
                    ? const SizedBox(
                        width: 16,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(LucideIcons.refreshCw, size: 16),
              ),
              const SizedBox(width: 8),
              if (!pm3.isConnected)
                Tooltip(
                  message: '启动 proxmark3.exe 并连接到所选 COM 串口，建立设备会话',
                  child: OutlinedButton.icon(
                    onPressed: pm3.isConnecting || pm3.selectedPort == null
                        ? null
                        : () => pm3.connect(),
                    icon: pm3.isConnecting
                        ? const SizedBox(
                            width: 12,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(LucideIcons.plugZap, size: 16),
                    label: Text(pm3.isConnecting ? '连接中...' : '连接'),
                  ),
                )
              else
                OutlinedButton.icon(
                  onPressed: pm3.isBusy ? null : () => pm3.disconnect(),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: p.error),
                  ),
                  icon: Icon(LucideIcons.unlink, size: 16, color: p.error),
                  label: Text('断开', style: TextStyle(color: p.error)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: p.bg,
              border: Border.all(color: p.border),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                LedSquare(
                  color: pm3.effectiveClientPath != null ? p.success : p.error,
                  size: 6,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    pm3.effectiveClientPath != null
                        ? '客户端已就绪 · 路径可在“设置”中修改'
                        : '未检测到 proxmark3.exe，请在“设置”中指定路径',
                    style: TextStyle(
                      fontSize: 13,
                      color: p.textMuted,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
