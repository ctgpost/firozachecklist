import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/checklist_data.dart';
import '../services/store.dart';

/// ভূমিকার চেকলিস্ট: টিক দিলে প্রোগ্রেস, সার্চ/ছাঁকনি, নোট, নিজের কাজ যোগ করা।
class ChecklistScreen extends StatefulWidget {
  const ChecklistScreen({
    super.key,
    required this.store,
    required this.dateKey,
    required this.dateLabel,
    required this.branch,
    required this.role,
    required this.onRoleChanged,
  });

  final ChecklistStore store;
  final String dateKey;
  final String dateLabel;
  final Branch branch;
  final Role role;
  final ValueChanged<Role> onRoleChanged;

  @override
  State<ChecklistScreen> createState() => _ChecklistScreenState();
}

class _ChecklistScreenState extends State<ChecklistScreen> {
  String _query = '';
  String _timeFilter = 'সব সময়';

  List<ChecklistItem> _allItems(DayState state) =>
      [...widget.role.items, ...state.customItems];

  List<String> _timeOptions(DayState state) {
    final times = _allItems(state).map((e) => e.time).toSet().toList();
    return ['সব সময়', ...times];
  }

  @override
  void didUpdateWidget(covariant ChecklistScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // ভূমিকা বদলালে সময়ের ছাঁকনি 'সব সময়'-এ ফেরে — নইলে অডিটরের
    // 'ক্যাশ' ছাঁকনি অ্যাকাউন্টেন্টে গিয়ে তালিকা খালি করে দিত।
    // সার্চের লেখা ইচ্ছে করেই রাখা হয় — সেটা সব ভূমিকাতেই প্রযোজ্য।
    _timeFilter = timeFilterAfterRoleChange(
      currentFilter: _timeFilter,
      oldRole: oldWidget.role,
      newRole: widget.role,
    );
  }

  String get _yesterdayKey {
    final date = DateTime.tryParse(widget.dateKey);
    if (date == null) return '';
    return ChecklistStore.dateKey(date.subtract(const Duration(days: 1)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final state = widget.store.getDay(
          widget.dateKey,
          widget.branch.id,
          widget.role,
        );
        final all = _allItems(state);
        final doneCount = all.where((e) => state.done.contains(e.id)).length;
        final progress = all.isEmpty ? 0.0 : doneCount / all.length;

        final query = _query.trim().toLowerCase();
        final filtered = all.where((item) {
          if (_timeFilter != 'সব সময়' && item.time != _timeFilter) {
            return false;
          }
          if (query.isEmpty) return true;
          return item.task.toLowerCase().contains(query) ||
              item.proof.toLowerCase().contains(query);
        }).toList();

        // গতকালের বাকি কাজ (একই শাখা + ভূমিকা) — শুধু দেখানো হয়, টিক দেওয়া হয় না।
        final yesterdayState = _yesterdayKey.isEmpty
            ? null
            : widget.store.getDay(
                _yesterdayKey,
                widget.branch.id,
                widget.role,
              );
        final yesterdayLeft = yesterdayState == null
            ? <ChecklistItem>[]
            : [...widget.role.items, ...yesterdayState.customItems]
                .where((e) => !yesterdayState.done.contains(e.id))
                .toList();

        return Column(
          children: [
            // ভূমিকার ট্যাব
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: SegmentedButton<Role>(
                segments: Role.values
                    .map(
                      (r) => ButtonSegment<Role>(
                        value: r,
                        label: Text(r.title),
                      ),
                    )
                    .toList(),
                selected: {widget.role},
                onSelectionChanged: (selected) {
                  widget.onRoleChanged(selected.first);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                widget.role.subtitle,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            // নামের ঘর — দিন/শাখা/ভূমিকা অনুযায়ী সংরক্ষিত হয়।
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: _StaffNameField(
                key: ValueKey(
                  'staff-${widget.dateKey}-${widget.branch.id}-${widget.role.id}',
                ),
                initialName: state.staffName,
                onChanged: (name) => widget.store.setStaffName(
                  widget.dateKey,
                  widget.branch.id,
                  widget.role,
                  name,
                ),
              ),
            ),
            // প্রোগ্রেস
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 10,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '$doneCount/${all.length}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                ],
              ),
            ),
            if (doneCount == all.length && all.isNotEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Row(
                  children: [
                    Icon(Icons.check_circle, color: Colors.green),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text('সব কাজ শেষ — দিনের হিসাব বন্ধ করার সময় হয়েছে।'),
                    ),
                  ],
                ),
              ),
            // সার্চ + সময়ের ছাঁকনি
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'কাজ খুঁজুন…',
                        prefixIcon: Icon(Icons.search),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DropdownButton<String>(
                    value: _timeOptions(state).contains(_timeFilter)
                        ? _timeFilter
                        : 'সব সময়',
                    items: _timeOptions(state)
                        .map(
                          (t) => DropdownMenuItem(value: t, child: Text(t)),
                        )
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _timeFilter = v ?? 'সব সময়'),
                  ),
                ],
              ),
            ),
            // গতকালের বাকি কাজ
            if (yesterdayLeft.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Card(
                  color: Theme.of(context).colorScheme.tertiaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'গতকালের বাকি কাজ (${yesterdayLeft.length}টি)',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        const Text('এগুলোতে টিক দেওয়া হয়নি — দরকার হলে আজকের তালিকায় যোগ করুন।'),
                        const SizedBox(height: 8),
                        ...yesterdayLeft.map((item) {
                          final note = yesterdayState?.notes[item.id] ?? '';
                          final alreadyAdded = state.customItems
                              .any((e) => e.task == item.task);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(item.task),
                                      if (note.isNotEmpty)
                                        Text(
                                          'নোট: $note',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: alreadyAdded
                                      ? null
                                      : () => _carryForward(
                                            context,
                                            item,
                                            note,
                                          ),
                                  child: Text(
                                    alreadyAdded ? 'যোগ করা হয়েছে' : 'আজকে যোগ করুন',
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ),
            // তালিকা
            Expanded(
              child: filtered.isEmpty
                  ? const Center(child: Text('কোনো কাজ মিলল না।'))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final done = state.done.contains(item.id);
                        final note = state.notes[item.id] ?? '';
                        final isCustom = item.id.startsWith('custom-');
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: CheckboxListTile(
                            value: done,
                            onChanged: (_) => widget.store.toggle(
                              widget.dateKey,
                              widget.branch.id,
                              widget.role,
                              item.id,
                            ),
                            title: Text(
                              item.task,
                              style: TextStyle(
                                decoration:
                                    done ? TextDecoration.lineThrough : null,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Wrap(
                                  spacing: 6,
                                  children: [
                                    Chip(
                                      label: Text(item.time),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    Chip(
                                      label: Text('প্রমাণ: ${item.proof}'),
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ),
                                if (note.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text('নোট: $note'),
                                ],
                              ],
                            ),
                            secondary: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.note_add_outlined),
                                  tooltip: 'নোট লিখুন',
                                  onPressed: () =>
                                      _editNote(context, state, item, note),
                                ),
                                if (isCustom)
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    tooltip: 'এই কাজটি মুছুন',
                                    onPressed: () => widget.store.removeCustomItem(
                                      widget.dateKey,
                                      widget.branch.id,
                                      widget.role,
                                      item.id,
                                    ),
                                  ),
                              ],
                            ),
                            controlAffinity: ListTileControlAffinity.leading,
                          ),
                        );
                      },
                    ),
            ),
            // নিচের কাজ: নিজের কাজ যোগ + সারসংক্ষেপ কপি + দিনের টিক মুছুন
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _addCustomItem(context),
                          icon: const Icon(Icons.add),
                          label: const Text('নিজের কাজ যোগ করুন'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () =>
                              _copySummary(context, state, all, doneCount),
                          icon: const Icon(Icons.copy),
                          label: const Text('সারসংক্ষেপ কপি'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmResetDay(context),
                      icon: const Icon(Icons.refresh),
                      label: const Text('দিনের টিক মুছুন'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _carryForward(
    BuildContext context,
    ChecklistItem item,
    String note,
  ) async {
    final newId = await widget.store.addCustomItem(
      widget.dateKey,
      widget.branch.id,
      widget.role,
      item.time,
      item.task,
    );
    if (note.isNotEmpty) {
      await widget.store.setNote(
        widget.dateKey,
        widget.branch.id,
        widget.role,
        newId,
        note,
      );
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('আজকের তালিকায় যোগ করা হয়েছে।')),
    );
  }

  Future<void> _confirmResetDay(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('দিনের টিক মুছবেন?'),
        content: const Text(
          'এই তারিখ, শাখা ও ভূমিকার সব টিক, নোট ও নিজের যোগ করা কাজ মুছে যাবে। '
          'ক্লোজিং ফরম, নাম ও সই থাকবে।',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('মুছে ফেলুন'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.store.resetDay(
      widget.dateKey,
      widget.branch.id,
      widget.role,
    );
  }

  Future<void> _editNote(
    BuildContext context,
    DayState state,
    ChecklistItem item,
    String current,
  ) async {
    final controller = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('নোট লিখুন'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'যেমন: অমিলের কারণ, ফলো-আপের অবস্থা…',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('সংরক্ষণ'),
          ),
        ],
      ),
    );
    if (result == null) return;
    await widget.store.setNote(
      widget.dateKey,
      widget.branch.id,
      widget.role,
      item.id,
      result,
    );
  }

  Future<void> _addCustomItem(BuildContext context) async {
    final taskController = TextEditingController();
    var time = 'দিনে';
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('নিজের কাজ যোগ করুন'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: taskController,
                autofocus: true,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'কাজটি কী?',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: time,
                decoration: const InputDecoration(
                  labelText: 'কখন',
                  border: OutlineInputBorder(),
                ),
                items: const ['সকাল', 'দিনে', 'বিকাল', 'বন্ধের আগে', 'রাতে']
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (v) =>
                    setDialogState(() => time = v ?? 'দিনে'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('যোগ করুন'),
            ),
          ],
        ),
      ),
    );
    if (result != true || taskController.text.trim().isEmpty) return;
    await widget.store.addCustomItem(
      widget.dateKey,
      widget.branch.id,
      widget.role,
      time,
      taskController.text.trim(),
    );
  }

  Future<void> _copySummary(
    BuildContext context,
    DayState state,
    List<ChecklistItem> all,
    int doneCount,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln('ফিরোজা এন্টারপ্রাইজ — ${widget.role.title}');
    buffer.writeln('${widget.branch.label} • ${widget.dateLabel}');
    if (state.staffName.trim().isNotEmpty) {
      buffer.writeln('নাম: ${state.staffName.trim()}');
    }
    buffer.writeln('অগ্রগতি: $doneCount/${all.length}');
    for (final item in all) {
      final mark = state.done.contains(item.id) ? '✓' : '☐';
      buffer.writeln('$mark [${item.time}] ${item.task}');
      final note = state.notes[item.id];
      if (note != null && note.isNotEmpty) buffer.writeln('    নোট: $note');
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('সারসংক্ষেপ কপি হয়েছে — WhatsApp-এ পাঠাতে পারবেন।')),
    );
  }
}

/// নামের ঘর — নিজের কন্ট্রোলার নিজের কাছেই থাকে, তাই টাইপ করার সময়
/// বাইরের rebuild-এ কার্সর সরে না। তারিখ/শাখা/ভূমিকা বদলালে key বদলে
/// নতুন করে তৈরি হয়, তখন নতুন দিনের নাম দিয়ে শুরু হয়।
class _StaffNameField extends StatefulWidget {
  const _StaffNameField({super.key, required this.initialName, required this.onChanged});

  final String initialName;
  final ValueChanged<String> onChanged;

  @override
  State<_StaffNameField> createState() => _StaffNameFieldState();
}

class _StaffNameFieldState extends State<_StaffNameField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      decoration: const InputDecoration(
        labelText: 'আপনার নাম',
        hintText: 'যেমন: রহিম উদ্দিন',
        prefixIcon: Icon(Icons.person_outline),
        border: OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: widget.onChanged,
    );
  }
}
