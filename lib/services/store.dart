import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/checklist_data.dart';

/// একদিনের এক শাখার এক ভূমিকার চেকলিস্টের অবস্থা।
class DayState {
  DayState({
    Set<String>? done,
    Map<String, String>? notes,
    List<ChecklistItem>? customItems,
    Map<String, String>? closing,
    String? closingNote,
    String? staffName,
    bool? signed,
    String? signaturePng,
  })  : done = done ?? <String>{},
        notes = notes ?? <String, String>{},
        customItems = customItems ?? <ChecklistItem>[],
        closing = closing ?? <String, String>{},
        closingNote = closingNote ?? '',
        staffName = staffName ?? '',
        signed = signed ?? false,
        signaturePng = signaturePng ?? '';

  final Set<String> done;
  final Map<String, String> notes;

  /// ব্যবহারকারী নিজে যোগ করা কাজ (এই দিন/শাখা/ভূমিকার জন্য)।
  final List<ChecklistItem> customItems;

  /// ক্লোজিং ফরমের ঘরগুলো: field id -> লেখা মান।
  final Map<String, String> closing;

  String closingNote;

  /// ওই দিন ওই ভূমিকার কাজ যিনি করেছেন, তাঁর নাম।
  String staffName;

  /// ক্লোজিং ফরমে সই (নাম + টিক) হয়েছে কিনা।
  bool signed;

  /// হাতে আঁকা সইয়ের PNG — base64 লেখা। খালি হলে সই আঁকা হয়নি।
  /// SharedPreferences-এ একটা দিনের JSON যাতে বেশি বড় না হয়, সেজন্য
  /// সই ১২০,০০০ অক্ষরের (প্রায় ৯০ KB) বেশি হলে রাখা হয় না
  /// (দেখুন capSignaturePng)।
  String signaturePng;

  Map<String, dynamic> toJson() => {
        'done': done.toList(),
        'notes': notes,
        'custom': customItems.map((e) => e.toJson()).toList(),
        'closing': closing,
        'closingNote': closingNote,
        'staffName': staffName,
        'signed': signed,
        'signaturePng': signaturePng,
      };

  factory DayState.fromJson(Map<String, dynamic> json) => DayState(
        done: ((json['done'] as List?) ?? [])
            .map((e) => e.toString())
            .toSet(),
        notes: ((json['notes'] as Map?) ?? {}).map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        ),
        customItems: ((json['custom'] as List?) ?? [])
            .map((e) => ChecklistItem.fromJson(
                  Map<String, dynamic>.from(e as Map),
                ))
            .toList(),
        closing: ((json['closing'] as Map?) ?? {}).map(
          (k, v) => MapEntry(k.toString(), v.toString()),
        ),
        closingNote: (json['closingNote'] as String?) ?? '',
        staffName: (json['staffName'] as String?) ?? '',
        signed: (json['signed'] as bool?) ?? false,
        signaturePng: (json['signaturePng'] as String?) ?? '',
      );
}

/// তারিখ + শাখা + ভূমিকা অনুযায়ী টিক, নোট ও ক্লোজিং ফোনে সংরক্ষণ করে।
/// চাবি: `firoza_day_<yyyy-mm-dd>_<branchId>_<roleId>` — প্রতিদিন প্রতিটি
/// শাখার তালিকা আলাদা থাকে, আগের দিনের টিক পরের দিনে ওঠে না।
/// এই চাবির ধরন কখনো বদলাবেন না — ইতিহাস স্ক্রিন পুরোনো দিনের চাবি
/// পড়েই সারসংক্ষেপ বানায়।
class ChecklistStore extends ChangeNotifier {
  ChecklistStore._(this._prefs);

  final SharedPreferences _prefs;

  static Future<ChecklistStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ChecklistStore._(prefs);
  }

  /// শেষবার বেছে নেওয়া শাখা ও তারিখ মনে রাখা হয়।
  String get lastBranchId =>
      _prefs.getString('firoza_last_branch') ?? branches.first.id;
  String get lastDateKey =>
      _prefs.getString('firoza_last_date') ?? _todayKey();

  Future<void> saveLastSelection(String branchId, String dateKey) async {
    await _prefs.setString('firoza_last_branch', branchId);
    await _prefs.setString('firoza_last_date', dateKey);
  }

  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static String _todayKey() => dateKey(DateTime.now());

  static String _key(String dateKey, String branchId, Role role) =>
      'firoza_day_${dateKey}_${branchId}_${role.id}';

  DayState getDay(String dateKey, String branchId, Role role) {
    final raw = _prefs.getString(_key(dateKey, branchId, role));
    if (raw == null || raw.isEmpty) return DayState();
    try {
      return DayState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return DayState();
    }
  }

  Future<void> _save(
    String dateKey,
    String branchId,
    Role role,
    DayState state,
  ) async {
    await _prefs.setString(_key(dateKey, branchId, role), jsonEncode(state.toJson()));
    notifyListeners();
  }

  Future<void> toggle(
    String dateKey,
    String branchId,
    Role role,
    String itemId,
  ) async {
    final state = getDay(dateKey, branchId, role);
    if (state.done.contains(itemId)) {
      state.done.remove(itemId);
    } else {
      state.done.add(itemId);
    }
    await _save(dateKey, branchId, role, state);
  }

  Future<void> setNote(
    String dateKey,
    String branchId,
    Role role,
    String itemId,
    String note,
  ) async {
    final state = getDay(dateKey, branchId, role);
    if (note.trim().isEmpty) {
      state.notes.remove(itemId);
    } else {
      state.notes[itemId] = note.trim();
    }
    await _save(dateKey, branchId, role, state);
  }

  /// নিজের কাজ যোগ করে নতুন কাজের আইডি ফেরত দেয় (গতকালের বাকি কাজ
  /// আজকে কপি করার সময় নোটটাও বসাতে এটা দরকার হয়)।
  Future<String> addCustomItem(
    String dateKey,
    String branchId,
    Role role,
    String time,
    String task,
  ) async {
    final state = getDay(dateKey, branchId, role);
    final id = 'custom-${DateTime.now().millisecondsSinceEpoch}';
    state.customItems.add(
      ChecklistItem(id: id, time: time, task: task, proof: 'নিজের কাজ'),
    );
    await _save(dateKey, branchId, role, state);
    return id;
  }

  Future<void> removeCustomItem(
    String dateKey,
    String branchId,
    Role role,
    String itemId,
  ) async {
    final state = getDay(dateKey, branchId, role);
    state.customItems.removeWhere((e) => e.id == itemId);
    state.done.remove(itemId);
    state.notes.remove(itemId);
    await _save(dateKey, branchId, role, state);
  }

  Future<void> setStaffName(
    String dateKey,
    String branchId,
    Role role,
    String name,
  ) async {
    final state = getDay(dateKey, branchId, role);
    state.staffName = name.trim();
    await _save(dateKey, branchId, role, state);
  }

  Future<void> setSigned(
    String dateKey,
    String branchId,
    Role role,
    bool signed,
  ) async {
    final state = getDay(dateKey, branchId, role);
    state.signed = signed;
    await _save(dateKey, branchId, role, state);
  }

  /// হাতে আঁকা সই সংরক্ষণ। base64 লেখা capSignaturePng()-এর সীমার
  /// বেশি হলে সংরক্ষণ করা হয় না — false ফেরত যায়।
  Future<bool> setSignature(
    String dateKey,
    String branchId,
    Role role,
    String base64Png,
  ) async {
    final capped = capSignaturePng(base64Png);
    if (capped == null) return false;
    final state = getDay(dateKey, branchId, role);
    state.signaturePng = capped;
    await _save(dateKey, branchId, role, state);
    return true;
  }

  Future<void> clearSignature(
    String dateKey,
    String branchId,
    Role role,
  ) async {
    final state = getDay(dateKey, branchId, role);
    state.signaturePng = '';
    await _save(dateKey, branchId, role, state);
  }

  // -------------------------------------------------------------------------
  // দৈনিক রিমাইন্ডার চালু/বন্ধ — ডিফল্ট চালু।
  // -------------------------------------------------------------------------

  bool get remindersEnabled =>
      _prefs.getBool('firoza_reminders_enabled') ?? true;

  Future<void> setRemindersEnabled(bool enabled) async {
    await _prefs.setBool('firoza_reminders_enabled', enabled);
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // ব্যাকআপ / রিস্টোর — সব সংরক্ষিত তথ্য একটাই JSON ফাইলে।
  // চাবি: `firoza_` দিয়ে শুরু হওয়া সব SharedPreferences চাবি।
  // দিনের চাবির ধরন (`firoza_day_…`) বদলানো হয়নি।
  // -------------------------------------------------------------------------

  /// সব তথ্য একটাই JSON-এ সাজানো (pure data — পরীক্ষা করা যায়)।
  Map<String, dynamic> exportBackup() => buildBackupData(_allFirozaEntries());

  Map<String, String> _allFirozaEntries() {
    final entries = <String, String>{};
    for (final key in _prefs.getKeys()) {
      if (!key.startsWith('firoza_')) continue;
      final value = _prefs.get(key);
      if (value is String) entries[key] = value;
      if (value is bool) entries[key] = 'bool:${value ? '1' : '0'}';
    }
    return entries;
  }

  /// ব্যাকআপ ফাইল থেকে পড়া এন্ট্রি ফোনে ফেরানো — ফাইলে যা আছে শুধু
  /// সেটাই বসে; ফাইলে নেই এমন পুরোনো তথ্য মোছা হয় না। কতগুলো চাবি
  /// বসানো হলো, সেই সংখ্যা ফেরত যায়।
  Future<int> importBackup(Map<String, String> entries) async {
    var count = 0;
    for (final entry in entries.entries) {
      if (entry.value.startsWith('bool:')) {
        await _prefs.setBool(entry.key, entry.value == 'bool:1');
      } else {
        await _prefs.setString(entry.key, entry.value);
      }
      count++;
    }
    notifyListeners();
    return count;
  }

  Future<void> setClosingValue(
    String dateKey,
    String branchId,
    Role role,
    String fieldId,
    String value,
  ) async {
    final state = getDay(dateKey, branchId, role);
    if (value.trim().isEmpty) {
      state.closing.remove(fieldId);
    } else {
      state.closing[fieldId] = value.trim();
    }
    await _save(dateKey, branchId, role, state);
  }

  Future<void> setClosingNote(
    String dateKey,
    String branchId,
    Role role,
    String note,
  ) async {
    final state = getDay(dateKey, branchId, role);
    state.closingNote = note;
    await _save(dateKey, branchId, role, state);
  }

  /// দিনের টিক মুছুন: শুধু টিক, নোট ও নিজের যোগ করা কাজ মুছে যায়।
  /// ক্লোজিং ফরম, ব্যতিক্রমের নোট, নাম ও সই থেকে যায় — টিক মুছলে
  /// ক্লোজিং মুছবে না, ক্লোজিং মুছলেও টিক মুছবে না।
  Future<void> resetDay(String dateKey, String branchId, Role role) async {
    final state = getDay(dateKey, branchId, role);
    final kept = DayState(
      closing: state.closing,
      closingNote: state.closingNote,
      staffName: state.staffName,
      signed: state.signed,
      signaturePng: state.signaturePng,
    );
    await _save(dateKey, branchId, role, kept);
  }

  // -------------------------------------------------------------------------
  // সাপ্তাহিক / মাসিক কাজের টিক — শাখা + সপ্তাহ/মাস অনুযায়ী আলাদা।
  // চাবি: `firoza_periodic_weekly_<branchId>_<সোমবারের তারিখ>`
  //       `firoza_periodic_monthly_<branchId>_<yyyy-MM>`
  // -------------------------------------------------------------------------

  static String weeklyPeriodKey(String branchId, DateTime date) {
    final monday = date.subtract(Duration(days: date.weekday - 1));
    return 'weekly_${branchId}_${dateKey(monday)}';
  }

  static String monthlyPeriodKey(String branchId, DateTime date) =>
      'monthly_${branchId}_${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';

  static String _periodicKey(String periodKey) =>
      'firoza_periodic_$periodKey';

  Set<String> getPeriodicDone(String periodKey) {
    final raw = _prefs.getString(_periodicKey(periodKey));
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toSet();
    } catch (_) {
      return <String>{};
    }
  }

  Future<void> togglePeriodic(String periodKey, String itemId) async {
    final done = getPeriodicDone(periodKey);
    if (done.contains(itemId)) {
      done.remove(itemId);
    } else {
      done.add(itemId);
    }
    await _prefs.setString(_periodicKey(periodKey), jsonEncode(done.toList()));
    notifyListeners();
  }

  // -------------------------------------------------------------------------
  // লাল সংকেত জানানো — শাখা + তারিখ অনুযায়ী সংরক্ষণ।
  // চাবি: `firoza_flags_<yyyy-mm-dd>_<branchId>` -> জানানো সংকেতের তালিকা।
  // -------------------------------------------------------------------------

  static String _flagKey(String dateKey, String branchId) =>
      'firoza_flags_${dateKey}_$branchId';

  List<String> getReportedFlags(String dateKey, String branchId) {
    final raw = _prefs.getString(_flagKey(dateKey, branchId));
    if (raw == null || raw.isEmpty) return <String>[];
    try {
      return (jsonDecode(raw) as List).map((e) => e.toString()).toList();
    } catch (_) {
      return <String>[];
    }
  }

  Future<void> reportFlag(
    String dateKey,
    String branchId,
    String flag,
  ) async {
    final flags = getReportedFlags(dateKey, branchId);
    if (flags.contains(flag)) return;
    flags.add(flag);
    await _prefs.setString(_flagKey(dateKey, branchId), jsonEncode(flags));
    notifyListeners();
  }
}

/// হাতে আঁকা সইয়ের base64 PNG-এর আকারের সীমা: ১২০,০০০ অক্ষর
/// (প্রায় ৯০ KB)। এর বেশি হলে null ফেরত — সংরক্ষণ করা হয় না, যাতে
/// একটা দিনের JSON SharedPreferences-এ অতিরিক্ত বড় না হয়।
String? capSignaturePng(String base64Png) {
  if (base64Png.isEmpty) return '';
  if (base64Png.length > 120000) return null;
  return base64Png;
}

/// ব্যাকআপ JSON বানানো — pure function, পরীক্ষা করা যায়।
/// ধরন: {'version': 1, 'exportedAt': ISO তারিখ, 'entries': {চাবি: মান}}।
Map<String, dynamic> buildBackupData(Map<String, String> entries) => {
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'entries': entries,
    };

/// ব্যাকআপ JSON পড়া — pure function। ঠিক থাকলে এন্ট্রির map ফেরত
/// দেয়; ভুল ধরন/ভার্সন হলে FormatException ছোড়ে।
Map<String, String> parseBackupData(String text) {
  final decoded = jsonDecode(text);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('ব্যাকআপ ফাইলটি ঠিক ধরনের নয়।');
  }
  if (decoded['version'] != 1) {
    throw const FormatException('এই ব্যাকআপ ফাইলের ভার্সন চেনা যায়নি।');
  }
  final rawEntries = decoded['entries'];
  if (rawEntries is! Map) {
    throw const FormatException('ব্যাকআপ ফাইলে কোনো তথ্য নেই।');
  }
  final entries = <String, String>{};
  for (final entry in rawEntries.entries) {
    final key = entry.key.toString();
    if (!key.startsWith('firoza_')) continue;
    entries[key] = entry.value.toString();
  }
  return entries;
}

/// চালুর সময় কোন তারিখ দেখাবে: সংরক্ষিত তারিখ আজকের হলেই সেটা,
/// নইলে আজকের তারিখ। পুরোনো তারিখে ভুল করে টিক দেওয়া ঠেকাতে।
DateTime resolveLaunchDate(String savedDateKey) {
  final parsed = DateTime.tryParse(savedDateKey);
  if (parsed == null) return DateTime.now();
  final now = DateTime.now();
  if (parsed.year == now.year &&
      parsed.month == now.month &&
      parsed.day == now.day) {
    return parsed;
  }
  return now;
}

/// ভূমিকা বদলালে সময়ের ছাঁকনি: একই ভূমিকায় থাকলে ছাঁকনি যেমন ছিল
/// তেমনই থাকে, ভূমিকা বদলালে 'সব সময়'-এ ফেরে (নইলে অডিটরের 'ক্যাশ'
/// ছাঁকনি অ্যাকাউন্টেন্টে গিয়ে তালিকা খালি করে দিত)।
String timeFilterAfterRoleChange({
  required String currentFilter,
  required Role oldRole,
  required Role newRole,
}) =>
    oldRole == newRole ? currentFilter : 'সব সময়';

/// সংখ্যা লেখা নিরাপদে পড়া: বাংলা সংখ্যা ও কমা থাকলেও চলে।
double parseAmount(String? raw) {
  if (raw == null) return 0;
  var text = raw.trim();
  if (text.isEmpty) return 0;
  const bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];
  for (var i = 0; i < bnDigits.length; i++) {
    text = text.replaceAll(bnDigits[i], i.toString());
  }
  text = text.replaceAll(',', '').replaceAll('৳', '').replaceAll('টাকা', '');
  return double.tryParse(text.trim()) ?? 0;
}

/// ক্লোজিং ফরমের মোট আদায়: নগদ + মোবাইল ব্যাংক + কিস্তি + পার্টনার।
double totalCollection(Map<String, String> closing) =>
    parseAmount(closing['cash-collection']) +
    parseAmount(closing['mobile-bank']) +
    parseAmount(closing['kisti-collection']) +
    parseAmount(closing['partner-received']);

/// ক্লোজিং ফরমের মোট খরচ: আজকের খরচ + সাপ্লায়ারকে পেমেন্ট।
double totalOut(Map<String, String> closing) =>
    parseAmount(closing['expense']) +
    parseAmount(closing['supplier-payment']);

/// প্রত্যাশিত হাতে ক্যাশ: ওপেনিং ক্যাশ + নগদ আদায় - খরচ - সাপ্লায়ার পেমেন্ট।
double expectedCash(Map<String, String> closing) =>
    parseAmount(closing['opening-cash']) +
    parseAmount(closing['cash-collection']) -
    parseAmount(closing['expense']) -
    parseAmount(closing['supplier-payment']);

/// ক্যাশ অমিল: হাতে ক্যাশ (গুনে) - ক্যাশ বই অনুযায়ী ব্যালান্স।
double cashDifference(Map<String, String> closing) =>
    parseAmount(closing['cash-counted']) - parseAmount(closing['cash-book']);

/// টাকার অঙ্ক লাখের ধাঁচে দেখানো: ১,২৫,০০০ / ১০,০০,০০০।
/// নিয়ম: শেষ ৩ অঙ্ক একসঙ্গে, তারপর প্রতি ২ অঙ্কে কমা।
String formatTaka(double value) {
  final isNegative = value < 0;
  final abs = value.abs();
  final whole = abs.truncate();
  final text = whole.toString();
  final buffer = StringBuffer();
  if (text.length <= 3) {
    buffer.write(text);
  } else {
    final lastThree = text.substring(text.length - 3);
    var rest = text.substring(0, text.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    buffer.write(groups.join(','));
    buffer.write(',$lastThree');
  }
  if (abs - whole > 0) {
    final fraction = ((abs - whole) * 100).round().toString().padLeft(2, '0');
    buffer.write('.$fraction');
  }
  return '${isNegative ? '-' : ''}৳${buffer.toString()}';
}
