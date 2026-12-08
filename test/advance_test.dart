import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'package:firoza_checklist/data/checklist_data.dart';
import 'package:firoza_checklist/services/reminders.dart';
import 'package:firoza_checklist/services/report_pdf.dart';
import 'package:firoza_checklist/services/store.dart';

/// ১x১ সাদা PNG — সইয়ের ছবি হিসেবে PDF টেস্টে ব্যবহার হয়।
const _tinyPngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

void main() {
  test('PDF রিপোর্ট বানানো যায় — বাংলা ফন্টসহ, %PDF দিয়ে শুরু', () async {
    final regular =
        File('assets/fonts/HindSiliguri-Regular.ttf').readAsBytesSync();
    final bold = File('assets/fonts/HindSiliguri-Bold.ttf').readAsBytesSync();
    final data = DailyReportData(
      branchLabel: 'Samsung • মৌচাক',
      dateLabel: '08/12/2026',
      roles: [
        RoleReport(
          role: Role.accountant,
          name: 'রহিম উদ্দিন',
          done: 14,
          total: 14,
          signed: true,
          signaturePng: base64Decode(_tinyPngBase64),
        ),
        const RoleReport(
          role: Role.manager,
          name: 'করিম মিয়া',
          done: 10,
          total: 13,
          signed: false,
        ),
        const RoleReport(
          role: Role.auditor,
          name: '',
          done: 11,
          total: 11,
          signed: true,
        ),
      ],
      closing: {
        'opening-cash': '10000',
        'total-sale': '150000',
        'cash-collection': '80000',
        'cash-counted': '45000',
        'cash-book': '46000',
        'cash-diff-reason': '১০০০ টাকার নোট কম পাওয়া গেছে',
      },
      closingNote: 'আগামীকাল সাপ্লায়ারকে পেমেন্ট দিতে হবে।',
      flags: ['ক্যাশ গণনায় বারবার অমিল, বা অমিলের ব্যাখ্যা নেই'],
    );
    final bytes = await buildDailyReportPdf(
      data,
      fontRegular: regular,
      fontBold: bold,
    );
    expect(bytes.length, greaterThan(1000));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('store থেকে রিপোর্টের তথ্য: অগ্রগতি, সই ও ক্যাশ অমিল ঠিক থাকে', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await ChecklistStore.load();
    const dateKey = '2026-12-08';
    await store.toggle(dateKey, 'samsung', Role.accountant, 'acc-01');
    await store.setStaffName(dateKey, 'samsung', Role.accountant, 'রহিম');
    await store.setSigned(dateKey, 'samsung', Role.accountant, true);
    await store.setClosingValue(
        dateKey, 'samsung', Role.accountant, 'cash-counted', '45000');
    await store.setClosingValue(
        dateKey, 'samsung', Role.accountant, 'cash-book', '46000');
    await store.reportFlag(dateKey, 'samsung', redFlags.first);

    final branch = branches.firstWhere((b) => b.id == 'samsung');
    final data = dailyReportFromStore(store, dateKey, '08/12/2026', branch);
    final acc = data.roles.firstWhere((r) => r.role == Role.accountant);
    expect(acc.done, 1);
    expect(acc.total, 14);
    expect(acc.name, 'রহিম');
    expect(acc.signed, isTrue);
    expect(cashDifference(data.closing), -1000);
    expect(data.flags, [redFlags.first]);
  });

  test('ব্যাকআপ JSON round-trip: তথ্য যায় ও ফেরে, ভুল ফাইল ধরা পড়ে', () {
    final entries = {
      'firoza_day_2026-12-08_samsung_accountant': '{"done":["acc-01"]}',
      'firoza_last_branch': 'samsung',
    };
    final data = buildBackupData(entries);
    expect(data['version'], 1);
    final text = jsonEncode(data);
    final parsed = parseBackupData(text);
    expect(parsed, entries);

    // firoza_ দিয়ে শুরু না হওয়া চাবি বাদ যায়।
    final withJunk = parseBackupData(jsonEncode(buildBackupData({
      'firoza_last_branch': 'vivo',
      'other_key': 'x',
    })));
    expect(withJunk.containsKey('other_key'), isFalse);
    expect(withJunk['firoza_last_branch'], 'vivo');

    expect(() => parseBackupData('not json'), throwsFormatException);
    expect(
      () => parseBackupData(jsonEncode({'version': 99, 'entries': {}})),
      throwsFormatException,
    );
    expect(
      () => parseBackupData(jsonEncode({'version': 1})),
      throwsFormatException,
    );
  });

  test('সইয়ের আকারের সীমা: ছোট সই চলে, বেশি বড় সই বাদ যায়', () {
    expect(capSignaturePng(''), '');
    expect(capSignaturePng('abc'), 'abc');
    final big = 'x' * 120001;
    expect(capSignaturePng(big), isNull);
    expect(capSignaturePng('x' * 120000), isNotNull);
  });

  test('পরের রিমাইন্ডারের সময়: আজকের সময় বাকি থাকলে আজ, নইলে কাল', () {
    tz.initializeTimeZones();
    final dhaka = tz.getLocation('Asia/Dhaka');
    tz.setLocalLocation(dhaka);
    // now-ও ঢাকার সময়েই দেওয়া হয় — ফোনে DateTime.now() ঢাকার
    // সময়ই হয়, তাই অ্যাপেও একইভাবে মেলে।
    final morning = nextDailyReminder(
      hour: 9,
      minute: 0,
      now: tz.TZDateTime(dhaka, 2026, 12, 8, 8, 0),
    );
    expect(morning.day, 8);
    expect(morning.hour, 9);

    final passed = nextDailyReminder(
      hour: 9,
      minute: 0,
      now: tz.TZDateTime(dhaka, 2026, 12, 8, 10, 0),
    );
    expect(passed.day, 9);
    expect(passed.hour, 9);

    final evening = nextDailyReminder(
      hour: 20,
      minute: 0,
      now: tz.TZDateTime(dhaka, 2026, 12, 8, 19, 30),
    );
    expect(evening.day, 8);
    expect(evening.hour, 20);
  });
}
