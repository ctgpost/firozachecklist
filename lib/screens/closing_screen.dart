import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../data/checklist_data.dart';
import '../services/report_pdf.dart';
import '../services/store.dart';
import '../widgets/signature_pad.dart';

/// দৈনিক ক্লোজিং ফরম: ঘরগুলো পূরণ করলেই ক্যাশ অমিল অটো-হিসাব হয়।
/// মানগুলো তারিখ + শাখা অনুযায়ী ফোনে সংরক্ষিত থাকে।
///
/// কার্সর-জাম্প ঠিক করা: কন্ট্রোলারের লেখা build()-এর ভেতরে আর
/// বদলানো হয় না। লেখা শুধু initState / didUpdateWidget-এ (তারিখ বা
/// শাখা বদলালে) আর ফরম মুছলে স্পষ্টভাবে সিঙ্ক করা হয় — টাইপের মাঝে
/// কার্সর আর শেষে সরে যায় না।
class ClosingScreen extends StatefulWidget {
  const ClosingScreen({
    super.key,
    required this.store,
    required this.dateKey,
    required this.dateLabel,
    required this.branch,
  });

  final ChecklistStore store;
  final String dateKey;
  final String dateLabel;
  final Branch branch;

  @override
  State<ClosingScreen> createState() => _ClosingScreenState();
}

class _ClosingScreenState extends State<ClosingScreen> {
  final Map<String, TextEditingController> _controllers = {};
  final Map<Role, TextEditingController> _signoffControllers = {};
  final TextEditingController _noteController = TextEditingController();

  DayState get _state => widget.store.getDay(
        widget.dateKey,
        widget.branch.id,
        Role.accountant,
      );

  @override
  void initState() {
    super.initState();
    _syncControllers(_state);
    _syncSignoffControllers();
  }

  @override
  void didUpdateWidget(covariant ClosingScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dateKey != widget.dateKey ||
        oldWidget.branch.id != widget.branch.id) {
      _syncControllers(_state);
      _syncSignoffControllers();
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    for (final c in _signoffControllers.values) {
      c.dispose();
    }
    _noteController.dispose();
    super.dispose();
  }

  /// কন্ট্রোলারে সংরক্ষিত মান বসানো — শুধু শুরুতে, তারিখ/শাখা বদলালে
  /// আর ফরম মুছলে ডাকা হয়; build()-এ কখনো ডাকা হয় না।
  void _syncControllers(DayState state) {
    for (final field in closingFields) {
      final saved = state.closing[field.id] ?? '';
      final controller = _controllers.putIfAbsent(
        field.id,
        () => TextEditingController(text: saved),
      );
      if (controller.text != saved) controller.text = saved;
    }
    if (_noteController.text != state.closingNote) {
      _noteController.text = state.closingNote;
    }
  }

  void _syncSignoffControllers() {
    for (final role in Role.values) {
      final saved = widget.store
          .getDay(widget.dateKey, widget.branch.id, role)
          .staffName;
      final controller = _signoffControllers.putIfAbsent(
        role,
        () => TextEditingController(text: saved),
      );
      if (controller.text != saved) controller.text = saved;
    }
  }

  double _value(DayState state, String fieldId) =>
      parseAmount(state.closing[fieldId]);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        // ক্লোজিং ফরম তিন ভূমিকার যেকোনো একজনের তালিকার সঙ্গে
        // একই দিন/শাখায় সংরক্ষিত হয় — অ্যাকাউন্টেন্টের ঘরে রাখা হলো।
        final state = _state;

        final counted = _value(state, 'cash-counted');
        final book = _value(state, 'cash-book');
        final difference = cashDifference(state.closing);
        final totalSale = _value(state, 'total-sale');
        final collection = totalCollection(state.closing);
        final out = totalOut(state.closing);
        final opening = _value(state, 'opening-cash');
        final expected = expectedCash(state.closing);
        final diffReason = state.closing['cash-diff-reason'] ?? '';
        final flags = widget.store.getReportedFlags(
          widget.dateKey,
          widget.branch.id,
        );
        final width = MediaQuery.of(context).size.width;
        final columns = width >= 700 ? 2 : 1;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'আজকের দিনের হিসাব এক পৃষ্ঠায়',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text('${widget.branch.label} • ${widget.dateLabel}'),
              const SizedBox(height: 12),
              // অটো-হিসাব কার্ড
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _SummaryRow(
                        label: 'মোট বিক্রি',
                        value: formatTaka(totalSale),
                      ),
                      const SizedBox(height: 6),
                      _SummaryRow(
                        label: 'মোট আদায় (নগদ + মোবাইল ব্যাংক + কিস্তি + পার্টনার)',
                        value: formatTaka(collection),
                      ),
                      const SizedBox(height: 6),
                      _SummaryRow(
                        label: 'মোট খরচ (খরচ + সাপ্লায়ার পেমেন্ট)',
                        value: formatTaka(out),
                      ),
                      const SizedBox(height: 6),
                      _SummaryRow(
                        label: 'ওপেনিং ক্যাশ',
                        value: formatTaka(opening),
                      ),
                      const SizedBox(height: 6),
                      _SummaryRow(
                        label: 'প্রত্যাশিত হাতে ক্যাশ',
                        value: formatTaka(expected),
                      ),
                      const SizedBox(height: 6),
                      _SummaryRow(
                        label: 'হাতে ক্যাশ (গুনে)',
                        value: formatTaka(counted),
                      ),
                      const SizedBox(height: 6),
                      _SummaryRow(
                        label: 'ক্যাশ বই অনুযায়ী',
                        value: formatTaka(book),
                      ),
                      const Divider(height: 20),
                      _SummaryRow(
                        label: 'ক্যাশ অমিল',
                        value: formatTaka(difference),
                        highlight: difference != 0,
                      ),
                      if (difference != 0) ...[
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text(
                            'অমিল থাকলে কারণ লিখে মালিককে জানান — পরের দিনের জন্য ফেলে রাখবেন না।',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (diffReason.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text('অমিলের কারণ: ${diffReason.trim()}'),
                          ),
                      ],
                      if (flags.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'আজ জানানো লাল সংকেত (${flags.length}টি): ${flags.join(' ; ')}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // ঘরগুলো: মোবাইলে ১ কলাম, বড় স্ক্রিনে ২ কলাম
              LayoutBuilder(
                builder: (context, constraints) {
                  final fieldWidth = columns == 2
                      ? (constraints.maxWidth - 12) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: closingFields.map((field) {
                      final controller = _controllers[field.id];
                      return SizedBox(
                        width: field.isText ? constraints.maxWidth : fieldWidth,
                        child: TextField(
                          controller: controller,
                          keyboardType: field.isText
                              ? TextInputType.text
                              : TextInputType.number,
                          decoration: InputDecoration(
                            labelText: field.label,
                            prefixText: field.isMoney ? '৳ ' : null,
                            suffixText: field.isMoney
                                ? null
                                : (field.isText ? null : 'টি'),
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (value) {
                            // টাইপ করার সঙ্গে সঙ্গে সংরক্ষণ — অ্যাপ বন্ধ হলেও মান থাকে।
                            widget.store.setClosingValue(
                              widget.dateKey,
                              widget.branch.id,
                              Role.accountant,
                              field.id,
                              value,
                            );
                          },
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _noteController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'আজকের ব্যতিক্রম ও আগামীকালের কাজ',
                  hintText: 'যেমন: অমিলের কারণ, বড় বকেয়া, আগামীকালের পেমেন্ট…',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) => widget.store.setClosingNote(
                  widget.dateKey,
                  widget.branch.id,
                  Role.accountant,
                  value,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _confirmReset(context),
                      icon: const Icon(Icons.refresh),
                      label: const Text('ফরম মুছুন'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _copyClosing(context, state, difference),
                      icon: const Icon(Icons.copy),
                      label: const Text('সারসংক্ষেপ কপি'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _downloadPdf(context),
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('PDF ডাউনলোড'),
                ),
              ),
              const SizedBox(height: 20),
              // সই: তিন ভূমিকা — নাম + টিক = সই, তারিখসহ।
              Text(
                'সই',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              ...Role.values.map((role) {
                final roleState = widget.store.getDay(
                  widget.dateKey,
                  widget.branch.id,
                  role,
                );
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          role.title,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _signoffControllers[role],
                          decoration: const InputDecoration(
                            labelText: 'নাম',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onChanged: (value) => widget.store.setStaffName(
                            widget.dateKey,
                            widget.branch.id,
                            role,
                            value,
                          ),
                        ),
                        CheckboxListTile(
                          value: roleState.signed,
                          onChanged: (v) => widget.store.setSigned(
                            widget.dateKey,
                            widget.branch.id,
                            role,
                            v ?? false,
                          ),
                          title: Text(
                            roleState.signed
                                ? 'সই হয়েছে — ${widget.dateLabel}'
                                : 'সই করলাম',
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                          contentPadding: EdgeInsets.zero,
                        ),
                        const SizedBox(height: 4),
                        const Text('সই আঁকুন (আঙুল দিয়ে):'),
                        const SizedBox(height: 6),
                        SignaturePadField(
                          store: widget.store,
                          dateKey: widget.dateKey,
                          branch: widget.branch,
                          role: role,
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

  Future<void> _confirmReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ফরম মুছবেন?'),
        content: const Text(
          'এই তারিখ ও শাখার ক্লোজিং ফরমের সব ঘর মুছে যাবে। চেকলিস্টের টিকগুলো থাকবে।',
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
    // শুধু ক্লোজিং ঘরগুলো মুছতে: মানগুলো খালি করে সংরক্ষণ করা হয়।
    for (final field in closingFields) {
      await widget.store.setClosingValue(
        widget.dateKey,
        widget.branch.id,
        Role.accountant,
        field.id,
        '',
      );
    }
    await widget.store.setClosingNote(
      widget.dateKey,
      widget.branch.id,
      Role.accountant,
      '',
    );
    // মুছে ফেলার পর কন্ট্রোলার একবার সিঙ্ক করা হয় — build-এ নয়।
    _syncControllers(_state);
  }

  /// দৈনিক রিপোর্টের PDF — ওয়েবে ডাউনলোড হয়, ফোনে শেয়ার/প্রিন্ট
  /// করার পর্দা খোলে। বাংলা লেখার জন্য Hind Siliguri ফন্ট PDF-এ বসানো হয়।
  Future<void> _downloadPdf(BuildContext context) async {
    try {
      final data = dailyReportFromStore(
        widget.store,
        widget.dateKey,
        widget.dateLabel,
        widget.branch,
      );
      final (regular, bold) = await loadReportFonts();
      final bytes = await buildDailyReportPdf(
        data,
        fontRegular: regular,
        fontBold: bold,
      );
      final fileName =
          'firoza-closing-${widget.dateKey}-${widget.branch.id}.pdf';
      await Printing.sharePdf(bytes: bytes, filename: fileName);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('PDF তৈরি হয়েছে।')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('PDF বানানো যায়নি: $e')),
      );
    }
  }

  Future<void> _copyClosing(
    BuildContext context,
    DayState state,
    double difference,
  ) async {
    final buffer = StringBuffer();
    buffer.writeln('ফিরোজা এন্টারপ্রাইজ — দৈনিক ক্লোজিং');
    buffer.writeln('${widget.branch.label} • ${widget.dateLabel}');
    for (final field in closingFields) {
      final raw = state.closing[field.id] ?? '';
      if (raw.trim().isEmpty) continue;
      final shown = field.isMoney
          ? formatTaka(parseAmount(raw))
          : raw.trim();
      buffer.writeln('${field.label}: $shown');
    }
    buffer.writeln('মোট আদায়: ${formatTaka(totalCollection(state.closing))}');
    buffer.writeln('মোট খরচ: ${formatTaka(totalOut(state.closing))}');
    buffer.writeln('প্রত্যাশিত হাতে ক্যাশ: ${formatTaka(expectedCash(state.closing))}');
    buffer.writeln('ক্যাশ অমিল: ${formatTaka(difference)}');
    if (difference != 0) {
      final reason = (state.closing['cash-diff-reason'] ?? '').trim();
      if (reason.isNotEmpty) buffer.writeln('অমিলের কারণ: $reason');
    }
    if (state.closingNote.trim().isNotEmpty) {
      buffer.writeln('ব্যতিক্রম/আগামীকাল: ${state.closingNote.trim()}');
    }
    final flags = widget.store.getReportedFlags(
      widget.dateKey,
      widget.branch.id,
    );
    if (flags.isNotEmpty) {
      buffer.writeln('আজ জানানো লাল সংকেত:');
      for (final flag in flags) {
        buffer.writeln('- $flag');
      }
    }
    buffer.writeln('সই:');
    for (final role in Role.values) {
      final roleState = widget.store.getDay(
        widget.dateKey,
        widget.branch.id,
        role,
      );
      final name = roleState.staffName.trim();
      buffer.writeln(
        '- ${role.title}: ${name.isEmpty ? '(নাম নেই)' : name} '
        '${roleState.signed ? '✓ ${widget.dateLabel}' : '(সই হয়নি)'}',
      );
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString()));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('ক্লোজিং সারসংক্ষেপ কপি হয়েছে।')),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
          color: highlight ? Theme.of(context).colorScheme.error : null,
        );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label)),
        Text(value, style: style),
      ],
    );
  }
}
