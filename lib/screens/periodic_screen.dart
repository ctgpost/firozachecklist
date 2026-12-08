import 'package:flutter/material.dart';

import '../data/checklist_data.dart';
import '../services/reminders.dart';
import '../services/store.dart';

/// সাপ্তাহিক ও মাসিক কাজ + লাল সংকেত + দিনের প্রবাহ + দায়িত্বের সারসংক্ষেপ।
///
/// সাপ্তাহিক কাজ শাখা + সপ্তাহে (সোমবারের তারিখে), মাসিক কাজ শাখা + মাসে
/// সংরক্ষিত হয় — প্রতি সপ্তাহে/মাসে নতুন করে টিক দিতে হয়।
class PeriodicScreen extends StatefulWidget {
  const PeriodicScreen({
    super.key,
    required this.store,
    required this.date,
    required this.dateKey,
    required this.dateLabel,
    required this.branch,
  });

  final ChecklistStore store;
  final DateTime date;
  final String dateKey;
  final String dateLabel;
  final Branch branch;

  @override
  State<PeriodicScreen> createState() => _PeriodicScreenState();
}

class _PeriodicScreenState extends State<PeriodicScreen> {
  @override
  Widget build(BuildContext context) {
    final weeklyKey = ChecklistStore.weeklyPeriodKey(widget.branch.id, widget.date);
    final monthlyKey = ChecklistStore.monthlyPeriodKey(widget.branch.id, widget.date);
    final reportedFlags = widget.store.getReportedFlags(
      widget.dateKey,
      widget.branch.id,
    );

    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final weeklyDone = widget.store.getPeriodicDone(weeklyKey);
        final monthlyDone = widget.store.getPeriodicDone(monthlyKey);
        final flagsNow = widget.store.getReportedFlags(
          widget.dateKey,
          widget.branch.id,
        );

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.branch.label} • ${widget.dateLabel}',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Text(
                'দিনের প্রবাহ',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              ...dayFlow.map(
                (step) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.schedule),
                    title: Text(step.$2),
                    subtitle: Text('${step.$1} • ${step.$3}'),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _PeriodicTaskSection(
                title: 'সাপ্তাহিক কাজ',
                tasks: weeklyTasks,
                done: weeklyDone,
                onToggle: (task) =>
                    widget.store.togglePeriodic(weeklyKey, task),
              ),
              const SizedBox(height: 16),
              _PeriodicTaskSection(
                title: 'মাসিক কাজ',
                tasks: monthlyTasks,
                done: monthlyDone,
                onToggle: (task) =>
                    widget.store.togglePeriodic(monthlyKey, task),
              ),
              const SizedBox(height: 16),
              Text(
                'লাল সংকেত — দেখলেই মালিককে জানান',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.error,
                    ),
              ),
              const SizedBox(height: 8),
              ...redFlags.map((flag) {
                final reported = flagsNow.contains(flag);
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber),
                    title: Text(flag),
                    subtitle: reported
                        ? Text('জানানো হয়েছে — ${widget.dateLabel}')
                        : null,
                    trailing: OutlinedButton(
                      onPressed: reported
                          ? null
                          : () => widget.store.reportFlag(
                                widget.dateKey,
                                widget.branch.id,
                                flag,
                              ),
                      child: Text(reported ? 'জানানো হয়েছে' : 'জানান'),
                    ),
                  ),
                );
              }),
              if (reportedFlags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'আজ জানানো হয়েছে (${reportedFlags.length}টি) — ক্লোজিং ও ইতিহাসের সারসংক্ষেপেও যাবে।',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'দায়িত্বের সারসংক্ষেপ',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Table(
                    columnWidths: const {
                      0: FlexColumnWidth(2),
                      1: FlexColumnWidth(1),
                      2: FlexColumnWidth(1),
                      3: FlexColumnWidth(1),
                    },
                    border: TableBorder.all(
                      color: Theme.of(context).dividerColor,
                    ),
                    children: [
                      const TableRow(
                        children: [
                          _MatrixCell('কাজ', bold: true),
                          _MatrixCell('ম্যানেজার', bold: true),
                          _MatrixCell('অ্যাকাউন্টেন্ট', bold: true),
                          _MatrixCell('অডিটর', bold: true),
                        ],
                      ),
                      ...responsibilityMatrix.map(
                        (row) => TableRow(
                          children: [
                            _MatrixCell(row.$1),
                            _MatrixCell(row.$2),
                            _MatrixCell(row.$3),
                            _MatrixCell(row.$4),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _ReminderCard(store: widget.store),
              const SizedBox(height: 16),
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'মূল নিয়ম: যে ব্যক্তি টাকা/মাল হাতে নেবেন, তিনি একা সেটির এন্ট্রি অনুমোদন করবেন না। '
                    'এন্ট্রি, অনুমোদন ও যাচাই — এই তিনটি কাজ যতটা সম্ভব আলাদা ব্যক্তি করবেন।',
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MatrixCell extends StatelessWidget {
  const _MatrixCell(this.text, {this.bold = false});

  final String text;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Text(
        text,
        style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null,
      ),
    );
  }
}

class _PeriodicTaskSection extends StatelessWidget {
  const _PeriodicTaskSection({
    required this.title,
    required this.tasks,
    required this.done,
    required this.onToggle,
  });

  final String title;
  final List<String> tasks;
  final Set<String> done;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final doneCount = tasks.where(done.contains).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
            Text(
              '$doneCount/${tasks.length}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: tasks.isEmpty ? 0 : doneCount / tasks.length,
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
        ),
        const SizedBox(height: 8),
        ...tasks.map(
          (task) => Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: CheckboxListTile(
              value: done.contains(task),
              onChanged: (_) => onToggle(task),
              title: Text(
                task,
                style: TextStyle(
                  decoration: done.contains(task)
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
              controlAffinity: ListTileControlAffinity.leading,
            ),
          ),
        ),
      ],
    );
  }
}

/// দৈনিক রিমাইন্ডার চালু/বন্ধ — ফোনে সকাল ৯টা ও রাত ৮টায় বাজে,
/// ওয়েবে কিছু করে না (সুইচ দেখায়, কিন্তু নোটিফিকেশন আসে না)।
class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.store});

  final ChecklistStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return Card(
          child: SwitchListTile(
            title: const Text('দৈনিক রিমাইন্ডার'),
            subtitle: const Text(
              'প্রতিদিন সকাল ৯টায় (দিন শুরু) ও রাত ৮টায় (ক্লোজিং) মনে করিয়ে দেবে। '
              'শুধু ফোনে কাজ করে — ওয়েবে নয়।',
            ),
            secondary: const Icon(Icons.notifications_outlined),
            value: store.remindersEnabled,
            onChanged: (enabled) async {
              await store.setRemindersEnabled(enabled);
              await ReminderService.instance.setEnabled(enabled);
            },
          ),
        );
      },
    );
  }
}
