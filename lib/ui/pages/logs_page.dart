import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../models/operation_log_entry.dart';
import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import '../widgets/panel_card.dart';

/// 操作日志页面：记录连接、读卡、验密、写入、破解、Magic 等历史流水
class LogsPage extends StatefulWidget {
  const LogsPage({super.key});

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  OperationLogStatus? _filter;

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);

    final filtered = _filter == null
        ? pm3.operationLogs
        : pm3.operationLogs.where((e) => e.status == _filter).toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelCard(
            title: '操作日志筛选',
            trailing: TextButton.icon(
              onPressed: pm3.operationLogs.isEmpty ? null : pm3.clearOperationLogs,
              icon: const Icon(LucideIcons.eraser, size: 16),
              label: const Text('清空日志'),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FilterBtn(
                  label: '全部 (${pm3.operationLogs.length})',
                  selected: _filter == null,
                  onTap: () => setState(() => _filter = null),
                ),
                _FilterBtn(
                  label: '成功',
                  selected: _filter == OperationLogStatus.success,
                  onTap: () =>
                      setState(() => _filter = OperationLogStatus.success),
                ),
                _FilterBtn(
                  label: '失败',
                  selected: _filter == OperationLogStatus.failed,
                  onTap: () =>
                      setState(() => _filter = OperationLogStatus.failed),
                ),
                _FilterBtn(
                  label: '系统信息',
                  selected: _filter == OperationLogStatus.info,
                  onTap: () => setState(() => _filter = OperationLogStatus.info),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: PanelCard(
              title: '操作历史流水',
              expandChild: true,
              showGrid: true,
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        '暂无符合条件的操作记录',
                        style: TextStyle(
                          fontSize: 13,
                          color: p.textMuted,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (ctx, i) {
                        final item = filtered[i];
                        final ledColor = switch (item.status) {
                          OperationLogStatus.success => p.success,
                          OperationLogStatus.failed => p.error,
                          OperationLogStatus.info => p.unread,
                        };
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          child: Row(
                            children: [
                              LedSquare(color: ledColor, size: 7),
                              const SizedBox(width: 8),
                              SizedBox(
                                width: 68,
                                child: Text(
                                  item.timeString,
                                  style: TextStyle(
                                    fontFamily: kMonoFont,
                                    fontSize: 13.5,
                                    color: p.textMuted,
                                  ),
                                ),
                              ),
                              Container(
                                width: 68,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: p.bg,
                                  border: Border.all(color: p.border),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.category,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(
                                width: 135,
                                child: Text(
                                  item.action,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: SelectableText(
                                  item.detail,
                                  style: TextStyle(
                                    fontFamily: kMonoFont,
                                    fontSize: 13.5,
                                    color: item.status == OperationLogStatus.failed
                                        ? p.error
                                        : p.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? p.amberBg : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? p.amber : p.borderStrong,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            color: selected ? p.amber : p.textPrimary,
          ),
        ),
      ),
    );
  }
}
