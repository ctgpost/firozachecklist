import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../data/checklist_data.dart';
import '../services/report_pdf.dart';
import '../services/store.dart';

/// ইতিহাস / মালিকের সারসংক্ষেপ: গত ৭ দিন, শাখা ও ভূমিকা অনুযায়ী
/// অগ্রগতি আর প্রতিদিনের ক্যাশ অমিল। পুরোনো দিনের সংরক্ষিত চাবি
/// পড়েই বানানো হয় — সংরক্ষণের ধরন বদলানো হয়নি।
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.store,
    required this.anchorDate,
    required this.dateLabel,
    required this.branch,
    this.onOpenBranch,
  });

  final ChecklistStore store;
  final DateTime anchorDate;
  final String dateLabel;
  final Branch branch;

  /// মালিকের ড্যাশবোর্ড থেকে শাখা চাপলে ওই শাখার আজকের চেকলিস্ট খোলে।
  final ValueChanged<Branch>? onOpenBranch;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Branch _branch;

  @override
  void initState() {
    super.initState();
    _branch = widget.branch;
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.branch.id != widget.branch.id) {
      _branch = widget.branch;
    }
  }

  String _label(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  (int, int) _progress(String dateKey, Role role) {
    final state = widget.store.getDay(dateKey, _branch.id, role);
    final all = [...role.items, ...state.customItems];
    final done = all.where((e) => state.done.contains(e.id)).length;
    return (done, all.length);
  }

  bool _hasAnyData(String dateKey) {
    for (final role in Role.values) {
      final state = widget.store.getDay(dateKey, _branch.id, role);
      if (state.done.isNotEmpty ||
          state.notes.isNotEmpty ||
          state.customItems.isNotEmpty ||
          state.closing.isNotEmpty ||
          state.staffName.isNotEmpty ||
          state.signed) {
        return true;
      }
    }
    return widget.store
        .getReportedFlags(dateKey, _branch.id)
        .isNotEmpty;
  }

  @override
  Widget build(BuildContext context) {
    final days = List<DateTime>.generate(
      7,
      (i) => widget.anchorDate.subtract(Duration(days: i)),
    );
    // মালিকের ড্যাশবোর্ড সবসময় আজকের (ক্যালেন্ডারের আজ, বাছা তারিখ নয়)।
    final todayKey = ChecklistStore.dateKey(DateTime.now());
    final todayLabel =
        '${DateTime.now().day.toString().padLeft(2, '0')}/${DateTime.now().month.toString().padLeft(2, '0')}/${DateTime.now().year}';

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'আজকের মালিকের সারসংক্ষেপ',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text('$todayLabel — সব শাখা এক নজরে (শাখা চাপলে আজকের চেকলিস্ট খুলবে)'),
              const SizedBox(height: 8),
              ...branches.map((branch) {
                var done = 0;
                var total = 0;
                for (final role in Role.values) {
                  final state = widget.store.getDay(todayKey, branch.id, role);
                  final all = [...role.items, ...state.customItems];
                  done += all.where((e) => state.done.contains(e.id)).length;
                  total += all.length;
                }
                final accountantState = widget.store.getDay(
                  todayKey,
                  branch.id,
                  Role.accountant,
                );
                final hasClosing = accountantState.closing.isNotEmpty;
                final diff = cashDifference(accountantState.closing);
                final flags = widget.store.getReportedFlags(todayKey, branch.id);
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(
                      branch.label,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      'কাজ: $done/$total'
                      '${hasClosing ? ' • ক্যাশ অমিল: ${formatTaka(diff)}' : ''}'
                      '${flags.isNotEmpty ? ' • লাল সংকেত: ${flags.length}টি' : ''}',
                      style: TextStyle(
                        color: hasClosing && diff != 0
                            ? Theme.of(context).colorScheme.error
                            : null,
                        fontWeight:
                            hasClosing && diff != 0 ? FontWeight.bold : null,
                      ),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => widget.onOpenBranch?.call(branch),
                  ),
                );
              }),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _exportBackup(context),
                      icon: const Icon(Icons.backup_outlined),
                      label: const Text('ব্যাকআপ নিন'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _importBackup(context),
                      icon: const Icon(Icons.restore_outlined),
                      label: const Text('ব্যাকআপ ফেরান'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'গত ৭ দিনের ইতিহাস',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text('${widget.dateLabel} পর্যন্ত — ${_branch.label}'),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<Branch>(
                      value: _branch,
                      decoration: const InputDecoration(
                        labelText: 'শাখা',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: branches
                          .map(
                            (b) => DropdownMenuItem(
                              value: b,
                              child: Text(b.label),
                            ),
                          )
                          .toList(),
                      onChanged: (b) {
                        if (b != null) setState(() => _branch = b);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => _copyAllBranchesSummary(context),
                    icon: const Icon(Icons.copy),
                    label: const Text('সব শাখার আজকের সারসংক্ষেপ'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...days.map((day) {
                final dateKey = ChecklistStore.dateKey(day);
                final hasData = _hasAnyData(dateKey);
                final accountantState = widget.store.getDay(
                  dateKey,
                  _branch.id,
                  Role.accountant,
                );
                final hasClosing = accountantState.closing.isNotEmpty;
                final diff = cashDifference(accountantState.closing);
                final flags = widget.store.getReportedFlags(
                  dateKey,
                  _branch.id,
                );
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _label(day),
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (hasClosing)
                              Text(
                                'ক্যাশ অমিল: ${formatTaka(diff)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: diff == 0
                                      ? Colors.green
                                      : Theme.of(context).colorScheme.error,
                                ),
                              ),
                            IconButton(
                              icon: const Icon(Icons.picture_as_pdf_outlined),
                              tooltip: 'এই দিনের PDF',
                              onPressed: () =>
                                  _downloadDayPdf(context, day, dateKey),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (!hasData)
                          const Text('এই দিনের কোনো তথ্য নেই।')
                        else
                          ...Role.values.map((role) {
                            final (done, total) = _progress(dateKey, role);
                            final name = widget.store
                                .getDay(dateKey, _branch.id, role)
                                .staffName;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      name.trim().isEmpty
                                          ? role.title
                                          : '${role.title} (${name.trim()})',
                                    ),
                                  ),
                                  Text(
                                    '$done/$total',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 90,
                                    child: LinearProgressIndicator(
                                      value:
                                          total == 0 ? 0 : done / total,
                                      minHeight: 8,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        if (flags.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'জানানো লাল সংকেত (${flags.length}টি): ${flags.join(' ; ')}',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  /// ওই দিনের ওই শাখার রিপোর্টের PDF — ক্লোজিং স্ক্রিনের মতোই।
  Future<void> _downloadDayPdf(
    BuildContext context,
    DateTime day,
    String dateKey,
  ) async {
    try {
      final data = dailyReportFromStore(
        widget.store,
        dateKey,
        _label(day),
        _branch,
      );
      final (regular, bold) = await loadReportFonts();
      final bytes = await buildDailyReportPdf(
        data,
        fontRegular: regular,
        fontBold: bold,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'firoza-closing-$dateKey-${_branch.id}.pdf',
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF বানানো যায়নি: $e')),
      );
    }
  }

  /// সব তথ্য একটাই JSON ফাইলে ব্যাকআপ — ফোনে শেয়ার হয়, ওয়েবে ডাউনলোড হয়।
  Future<void> _exportBackup(BuildContext context) async {
    try {
      final data = widget.store.exportBackup();
      final bytes = utf8.encode(jsonEncode(data));
      final fileName =
          'firoza-checklist-backup-${ChecklistStore.dateKey(DateTime.now())}.json';
      await Share.shareXFiles(
        [XFile.fromData(bytes, name: fileName, mimeType: 'application/json')],
        subject: 'ফিরোজা চেকলিস্ট ব্যাকআপ',
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ব্যাকআপ নেওয়া যায়নি: $e')),
      );
    }
  }

  /// ব্যাকআপ JSON ফাইল থেকে তথ্য ফেরানো — কনফার্ম করলে ফাইলে যা আছে
  /// শুধু সেটাই বসে; ফাইলে নেই এমন পুরোনো তথ্য মোছা হয় না।
  Future<void> _importBackup(BuildContext context) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
        withData: true,
      );
      final bytes = result?.files.single.bytes;
      if (result == null || bytes == null) return;
      final entries = parseBackupData(utf8.decode(bytes));
      if (!context.mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('ব্যাকআপ ফেরাবেন?'),
          content: Text(
            'ফাইলে ${entries.length}টি তথ্য আছে — এগুলো ফোনের তথ্যের সঙ্গে '
            'মিলিয়ে বসানো হবে। ফাইলে নেই এমন পুরোনো তথ্য মোছা হবে না।',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('ফেরান'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      final count = await widget.store.importBackup(entries);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ব্যাকআপ ফেরানো হয়েছে — $countটি তথ্য বসেছে।')),
      );
    } on FormatException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ফাইলটি ব্যাকআপ নয়: ${e.message}')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ব্যাকআপ ফেরানো যায়নি: $e')),
      );
    }
  }

  Future<void> _copyAllBranchesSummary(BuildContext context) async {
    final dateKey = ChecklistStore.dateKey(widget.anchorDate);
    final buffer = StringBuffer();
    buffer.writeln('ফিরোজা এন্টারপ্রাইজ — সব শাখার আজকের সারসংক্ষেপ');
    buffer.writeln(widget.dateLabel);
    for (final branch in branches) {
      buffer.writeln('');
      buffer.writeln(branch.label);
      for (final role in Role.values) {
        final state = widget.store.getDay(dateKey, branch.id, role);
        final all = [...role.items, ...state.customItems];
        final done = all.where((e) => state.done.contains(e.id)).length;
        final name = state.staffName.trim();
        buffer.writeln(
          '- ${role.title}${name.isEmpty ? '' : ' ($name)'}: $done/${all.length}',
        );
      }
      final accountantState =
          widget.store.getDay(dateKey, branch.id, Role.accountant);
      if (accountantState.closing.isNotEmpty) {
        buffer.writeln(
          '  ক্যাশ অমিল: ${formatTaka(cashDifference(accountantState.closing))}',
        );
        final reason =
            (accountantState.closing['cash-diff-reason'] ?? '').trim();
        if (reason.isNotEmpty) buffer.writeln('  অমিলের কারণ: $reason');
      }
      final flags = widget.store.getReportedFlags(dateKey, branch.id);
      if (flags.isNotEmpty) {
        buffer.writeln('  জানানো লাল সংকেত: ${flags.join(' ; ')}');
      }
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('সব শাখার সারসংক্ষেপ কপি হয়েছে।')),
    );
  }
}
