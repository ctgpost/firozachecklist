import 'package:flutter/material.dart';

import 'data/checklist_data.dart';
import 'screens/checklist_screen.dart';
import 'screens/closing_screen.dart';
import 'screens/history_screen.dart';
import 'screens/periodic_screen.dart';
import 'services/reminders.dart';
import 'services/store.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await ChecklistStore.load();
  // দৈনিক রিমাইন্ডার — ওয়েবে কিছু করে না, ফোনে ৯টা ও রাত ৮টায় বাজে।
  if (store.remindersEnabled) {
    await ReminderService.instance.setEnabled(true);
  }
  runApp(FirozaChecklistApp(store: store));
}

class FirozaChecklistApp extends StatelessWidget {
  const FirozaChecklistApp({super.key, required this.store});

  final ChecklistStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ফিরোজা দৈনিক চেকলিস্ট',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B7A6E),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        fontFamily: 'Hind Siliguri',
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B7A6E),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        fontFamily: 'Hind Siliguri',
      ),
      home: HomeScreen(store: store),
    );
  }
}

/// মূল স্ক্রিন: তারিখ + শাখা বাছাই, ভূমিকার ট্যাব, নিচে/পাশে নেভিগেশন।
///
/// Responsive নিয়ম:
/// - চওড়া < 600: BottomNavigationBar + এক কলাম।
/// - চওড়া >= 600: NavigationRail (পাশে) + মাঝখানে সর্বোচ্চ 900px কনটেন্ট।
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.store});

  final ChecklistStore store;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late DateTime _date;
  late Branch _branch;
  Role _role = Role.accountant;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    // সংরক্ষিত তারিখ আজকের হলেই সেটা নেওয়া হয়, নইলে আজকের তারিখ —
    // কয়েক দিন আগের তারিখে ভুল করে টিক দেওয়া ঠেকাতে।
    _date = resolveLaunchDate(widget.store.lastDateKey);
    final lastId = widget.store.lastBranchId;
    _branch = branches.firstWhere(
      (b) => b.id == lastId,
      orElse: () => branches.first,
    );
  }

  bool get _isToday => ChecklistStore.dateKey(DateTime.now()) == _dateKey;

  /// মালিকের ড্যাশবোর্ড থেকে শাখা চাপলে: ওই শাখার আজকের চেকলিস্ট খুলে যায়।
  Future<void> _openBranchToday(Branch branch) async {
    setState(() {
      _branch = branch;
      _date = DateTime.now();
      _page = 0;
    });
    await widget.store.saveLastSelection(branch.id, _dateKey);
  }

  Future<void> _goToday() async {
    setState(() => _date = DateTime.now());
    await widget.store.saveLastSelection(_branch.id, _dateKey);
  }

  String get _dateKey => ChecklistStore.dateKey(_date);

  String get _dateLabel =>
      '${_date.day.toString().padLeft(2, '0')}/'
      '${_date.month.toString().padLeft(2, '0')}/${_date.year}';

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime(2035),
      helpText: 'তারিখ বাছুন',
      cancelText: 'বাতিল',
      confirmText: 'ঠিক আছে',
    );
    if (picked == null) return;
    setState(() => _date = picked);
    await widget.store.saveLastSelection(_branch.id, _dateKey);
  }

  Future<void> _pickBranch() async {
    final picked = await showDialog<Branch>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('শপ / হাউজ বাছুন'),
        children: branches
            .map(
              (b) => SimpleDialogOption(
                onPressed: () => Navigator.of(context).pop(b),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text(
                    b.label,
                    style: TextStyle(
                      fontWeight:
                          b.id == _branch.id ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
    if (picked == null) return;
    setState(() => _branch = picked);
    await widget.store.saveLastSelection(_branch.id, _dateKey);
  }

  Widget _pageBody() {
    switch (_page) {
      case 1:
        // তারিখ/শাখা বদলালে ClosingScreen নতুন করে তৈরি হয় — কন্ট্রোলার
        // নতুন তারিখের মান দিয়ে শুরু হয়, টাইপের মাঝে কার্সর সরবে না।
        return ClosingScreen(
          key: ValueKey('closing-$_dateKey-${_branch.id}'),
          store: widget.store,
          dateKey: _dateKey,
          dateLabel: _dateLabel,
          branch: _branch,
        );
      case 2:
        return PeriodicScreen(
          store: widget.store,
          date: _date,
          dateKey: _dateKey,
          dateLabel: _dateLabel,
          branch: _branch,
        );
      case 3:
        return HistoryScreen(
          store: widget.store,
          anchorDate: _date,
          dateLabel: _dateLabel,
          branch: _branch,
          onOpenBranch: _openBranchToday,
        );
      case 0:
      default:
        return ChecklistScreen(
          store: widget.store,
          dateKey: _dateKey,
          dateLabel: _dateLabel,
          branch: _branch,
          role: _role,
          onRoleChanged: (role) => setState(() => _role = role),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 600;

    const destinations = [
      NavigationDestination(
        icon: Icon(Icons.checklist_outlined),
        selectedIcon: Icon(Icons.checklist),
        label: 'চেকলিস্ট',
      ),
      NavigationDestination(
        icon: Icon(Icons.receipt_long_outlined),
        selectedIcon: Icon(Icons.receipt_long),
        label: 'ক্লোজিং',
      ),
      NavigationDestination(
        icon: Icon(Icons.calendar_month_outlined),
        selectedIcon: Icon(Icons.calendar_month),
        label: 'সাপ্তাহিক',
      ),
      NavigationDestination(
        icon: Icon(Icons.history_outlined),
        selectedIcon: Icon(Icons.history),
        label: 'ইতিহাস',
      ),
    ];

    const railDestinations = [
      NavigationRailDestination(
        icon: Icon(Icons.checklist_outlined),
        selectedIcon: Icon(Icons.checklist),
        label: Text('চেকলিস্ট'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.receipt_long_outlined),
        selectedIcon: Icon(Icons.receipt_long),
        label: Text('ক্লোজিং'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.calendar_month_outlined),
        selectedIcon: Icon(Icons.calendar_month),
        label: Text('সাপ্তাহিক'),
      ),
      NavigationRailDestination(
        icon: Icon(Icons.history_outlined),
        selectedIcon: Icon(Icons.history),
        label: Text('ইতিহাস'),
      ),
    ];

    final header = _Header(
      dateLabel: _dateLabel,
      branch: _branch,
      onPickDate: _pickDate,
      onPickBranch: _pickBranch,
      showTodayButton: !_isToday,
      onGoToday: _goToday,
    );

    final content = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: Column(
          children: [
            header,
            Expanded(child: _pageBody()),
          ],
        ),
      ),
    );

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _page,
              onDestinationSelected: (i) => setState(() => _page = i),
              labelType: NavigationRailLabelType.all,
              destinations: railDestinations,
            ),
            const VerticalDivider(width: 1),
            Expanded(child: content),
          ],
        ),
      );
    }

    return Scaffold(
      body: SafeArea(child: content),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _page,
        onDestinationSelected: (i) => setState(() => _page = i),
        destinations: destinations,
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.dateLabel,
    required this.branch,
    required this.onPickDate,
    required this.onPickBranch,
    required this.showTodayButton,
    required this.onGoToday,
  });

  final String dateLabel;
  final Branch branch;
  final VoidCallback onPickDate;
  final VoidCallback onPickBranch;
  final bool showTodayButton;
  final VoidCallback onGoToday;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ফিরোজা এন্টারপ্রাইজ',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            'দৈনিক কাজের চেকলিস্ট — অ্যাকাউন্টেন্ট, ম্যানেজার ও অডিটর',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(Icons.calendar_today, size: 18),
                label: Text(dateLabel),
                onPressed: onPickDate,
              ),
              if (showTodayButton)
                ActionChip(
                  avatar: const Icon(Icons.today, size: 18),
                  label: const Text('আজ'),
                  onPressed: onGoToday,
                ),
              ActionChip(
                avatar: const Icon(Icons.store, size: 18),
                label: Text(branch.label),
                onPressed: onPickBranch,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
