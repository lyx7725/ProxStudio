import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../models/pipeline_model.dart';
import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import '../widgets/drag_splitter.dart';
import '../widgets/panel_card.dart';

/// 批处理脚本编排页面：图形化拖拽排序 + 保存复用 + 一键顺序执行
class PipelinePage extends StatefulWidget {
  const PipelinePage({super.key});

  @override
  State<PipelinePage> createState() => _PipelinePageState();
}

class _PipelinePageState extends State<PipelinePage> {
  final _nameCtrl = TextEditingController(text: '我的常用读卡流程');
  String _editingId = 'custom_${DateTime.now().millisecondsSinceEpoch}';
  List<PipelineStep> _steps = [
    const PipelineStep(id: 'init_1', kind: PipelineStepKind.readCardInfo),
    const PipelineStep(id: 'init_2', kind: PipelineStepKind.verifyKeys),
    const PipelineStep(id: 'init_3', kind: PipelineStepKind.readAllSectors),
  ];
  final Map<int, String> _stepStates = {};
  bool _running = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  void _addStep(PipelineStepKind kind) {
    setState(() {
      _steps = [
        ..._steps,
        PipelineStep(
          id: '${kind.name}_${DateTime.now().microsecondsSinceEpoch}',
          kind: kind,
          customCommand: kind == PipelineStepKind.customCommand ? 'hf search' : '',
        ),
      ];
      _stepStates.clear();
    });
  }

  void _loadWorkflow(PipelineWorkflow wf) {
    setState(() {
      _editingId = wf.id;
      _nameCtrl.text = wf.name;
      _steps = wf.steps.map((s) => s.copyWith()).toList();
      _stepStates.clear();
    });
  }

  Future<void> _runCurrent() async {
    setState(() {
      _running = true;
      _stepStates.clear();
    });
    await context.read<Pm3Provider>().runPipeline(
      _steps,
      onStepState: (idx, state) {
        if (mounted) {
          setState(() => _stepStates[idx] = state);
        }
      },
    );
    if (mounted) {
      setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);

    return Padding(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxLeft = (constraints.maxWidth - 420).clamp(260.0, 540.0);
          final leftWidth = pm3.pipelineLeftWidth.clamp(240.0, maxLeft);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 左侧：已保存流程 + 动作积木库（宽度可拖拽调整并记忆）
              SizedBox(
                width: leftWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PanelCard(
                  title: '已保存流程 (${pm3.savedWorkflows.length})',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (pm3.savedWorkflows.isEmpty)
                        Text(
                          '暂无保存流程',
                          style: TextStyle(fontSize: 13.5, color: p.textMuted),
                        )
                      else
                        ...pm3.savedWorkflows.map((wf) {
                          final selected = wf.id == _editingId;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            decoration: BoxDecoration(
                              color: selected ? p.panelRaised : p.bg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: selected ? p.amber : p.border,
                              ),
                            ),
                            child: Material(
                              type: MaterialType.transparency,
                              child: ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              onTap: () => _loadWorkflow(wf),
                              title: Text(
                                wf.name,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: p.textPrimary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${wf.steps.length} 个步骤',
                                style: TextStyle(
                                  fontFamily: kMonoFont,
                                  fontSize: 12.5,
                                  color: p.textMuted,
                                ),
                              ),
                              trailing: IconButton(
                                icon: Icon(
                                  LucideIcons.trash2,
                                  size: 16,
                                  color: p.error,
                                ),
                                onPressed: () => pm3.deleteWorkflow(wf.id),
                              ),
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: PanelCard(
                    title: '添加动作积木',
                    expandChild: true,
                    child: ListView(
                      children: PipelineStepKind.values.map((kind) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.all(8),
                            ),
                            onPressed: _running ? null : () => _addStep(kind),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(LucideIcons.plus, size: 16, color: p.amber),
                                    const SizedBox(width: 8),
                                    Text(
                                      kind.label,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  kind.description,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: p.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          DragSplitter.vertical(
            onDragDelta: (dx) {
              pm3.setPipelineLeftWidth(
                (leftWidth + dx).clamp(240.0, maxLeft),
              );
            },
            onDragEnd: () =>
                pm3.setPipelineLeftWidth(pm3.pipelineLeftWidth, persist: true),
            onDoubleTap: () => pm3.setPipelineLeftWidth(300.0, persist: true),
          ),

          // 右侧：可拖拽排序的流程编排区
          Expanded(
            child: PanelCard(
              title: '流程步骤编排（拖拽调整顺序）',
              expandChild: true,
              showGrid: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: _running
                        ? null
                        : () {
                            final name = _nameCtrl.text.trim().isEmpty
                                ? '未命名流程'
                                : _nameCtrl.text.trim();
                            pm3.saveWorkflow(
                              PipelineWorkflow(
                                id: _editingId,
                                name: name,
                                steps: _steps,
                              ),
                            );
                          },
                    icon: const Icon(LucideIcons.save, size: 16),
                    label: const Text('保存流程'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed:
                        (_running || !pm3.isConnected) ? null : _runCurrent,
                    icon: const Icon(LucideIcons.play, size: 16),
                    label: Text(_running ? '正在执行...' : '运行流程'),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: '流程名称',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: _steps.isEmpty
                        ? Center(
                            child: Text(
                              '请从左侧点击“添加动作积木”构建批处理流程。',
                              style: TextStyle(color: p.textMuted),
                            ),
                          )
                        : ReorderableListView.builder(
                            buildDefaultDragHandles: false,
                            itemCount: _steps.length,
                            onReorder: (oldIdx, newIdx) {
                              setState(() {
                                if (newIdx > oldIdx) newIdx--;
                                final item = _steps.removeAt(oldIdx);
                                _steps.insert(newIdx, item);
                                _stepStates.clear();
                              });
                            },
                            itemBuilder: (ctx, i) {
                              final step = _steps[i];
                              final state = _stepStates[i];
                              final led = switch (state) {
                                'running' => p.amber,
                                'done' => p.success,
                                'error' => p.error,
                                _ => p.unread,
                              };
                              return Container(
                                key: ValueKey(step.id),
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: p.panel,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: state == 'running'
                                        ? p.amber
                                        : p.border,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    ReorderableDragStartListener(
                                      index: i,
                                      child: Icon(
                                        LucideIcons.gripVertical,
                                        size: 18,
                                        color: p.textMuted,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    LedSquare(color: led, size: 7),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 28,
                                      child: Text(
                                        '#${i + 1}',
                                        style: TextStyle(
                                          fontFamily: kMonoFont,
                                          fontWeight: FontWeight.w600,
                                          color: p.amber,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            step.kind.label,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: step.enabled
                                                  ? p.textPrimary
                                                  : p.textMuted,
                                            ),
                                          ),
                                          if (step.kind ==
                                              PipelineStepKind.customCommand)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.only(top: 6),
                                              child: TextFormField(
                                                initialValue:
                                                    step.customCommand,
                                                style: const TextStyle(
                                                  fontFamily: kMonoFont,
                                                  fontSize: 13.5,
                                                ),
                                                decoration:
                                                    const InputDecoration(
                                                  labelText: '自定义命令',
                                                ),
                                                onChanged: (v) {
                                                  _steps[i] = step.copyWith(
                                                    customCommand: v,
                                                  );
                                                },
                                              ),
                                            )
                                          else
                                            Text(
                                              step.kind.description,
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: p.textMuted,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Checkbox(
                                      value: step.enabled,
                                      onChanged: _running
                                          ? null
                                          : (v) => setState(() {
                                                _steps[i] = step.copyWith(
                                                  enabled: v ?? true,
                                                );
                                              }),
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        LucideIcons.x,
                                        size: 16,
                                        color: p.textMuted,
                                      ),
                                      onPressed: _running
                                          ? null
                                          : () => setState(() {
                                                _steps.removeAt(i);
                                                _stepStates.clear();
                                              }),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
        },
      ),
    );
  }
}
