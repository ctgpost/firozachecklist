import 'package:flutter_test/flutter_test.dart';
import 'package:firoza_checklist/data/checklist_data.dart';
import 'package:firoza_checklist/services/store.dart';

void main() {
  test('PDF-এর হুবহু সংখ্যা: অ্যাকাউন্টেন্ট ১৪, ম্যানেজার ১৩, অডিটর ১১', () {
    expect(Role.accountant.items.length, 14);
    expect(Role.manager.items.length, 13);
    expect(Role.auditor.items.length, 11);
  });

  test('৯টি শাখা: ১টি হাউজ + ৮টি ব্র্যান্ড শপ', () {
    expect(branches.length, 9);
    expect(branches.first.id, 'house');
    expect(branches.map((b) => b.name), containsAll(['Samsung', 'Vivo', 'Oppo', 'itel', 'Tecno', 'Infinix', 'Xiaomi', 'Honor']));
  });

  test('ক্লোজিং ফরমের ১৪টি ঘর: PDF-এর ১৩টি + ওপেনিং ক্যাশ', () {
    expect(closingFields.length, 14);
    expect(closingFields.map((f) => f.id),
        containsAll(['opening-cash', 'cash-diff-reason']));
    final reason =
        closingFields.firstWhere((f) => f.id == 'cash-diff-reason');
    expect(reason.isText, isTrue);
  });

  test('দায়িত্বের সারসংক্ষেপ: PDF পৃষ্ঠা ৬-এর ৪টি সারি', () {
    expect(responsibilityMatrix.length, 4);
    expect(responsibilityMatrix.first.$1, 'বিক্রি ও স্টক হস্তান্তর');
    expect(responsibilityMatrix.first.$2, 'করেন');
    expect(responsibilityMatrix.first.$3, 'এন্ট্রি দেন');
    expect(responsibilityMatrix.first.$4, 'নমুনা যাচাই');
  });

  test('বাংলা সংখ্যা ও কমাসহ টাকা পড়া যায়', () {
    expect(parseAmount('১,২৫,০০০'), 125000);
    expect(parseAmount('৳ ৫০০'), 500);
    expect(parseAmount(''), 0);
    expect(parseAmount(null), 0);
  });

  test('টাকার ফরম্যাট — লাখের ধাঁচে', () {
    expect(formatTaka(125000), '৳1,25,000');
    expect(formatTaka(1000000), '৳10,00,000');
    expect(formatTaka(12500), '৳12,500');
    expect(formatTaka(1000), '৳1,000');
    expect(formatTaka(999), '৳999');
    expect(formatTaka(-500), '-৳500');
    expect(formatTaka(0), '৳0');
    expect(formatTaka(125000.5), '৳1,25,000.50');
  });

  test('চালুর তারিখ: সংরক্ষিত তারিখ আজকের হলেই সেটা, নইলে আজ', () {
    final today = DateTime.now();
    final todayKey = ChecklistStore.dateKey(today);
    final resolvedToday = resolveLaunchDate(todayKey);
    expect(resolvedToday.year, today.year);
    expect(resolvedToday.month, today.month);
    expect(resolvedToday.day, today.day);

    final resolvedOld = resolveLaunchDate('2020-01-01');
    expect(resolvedOld.year, today.year);
    expect(resolvedOld.month, today.month);
    expect(resolvedOld.day, today.day);

    expect(resolveLaunchDate('not-a-date').day, today.day);
  });

  test('ভূমিকা বদলালে সময়ের ছাঁকনি ফেরে, একই ভূমিকায় থাকে', () {
    expect(
      timeFilterAfterRoleChange(
        currentFilter: 'ক্যাশ',
        oldRole: Role.auditor,
        newRole: Role.accountant,
      ),
      'সব সময়',
    );
    expect(
      timeFilterAfterRoleChange(
        currentFilter: 'ক্যাশ',
        oldRole: Role.auditor,
        newRole: Role.auditor,
      ),
      'ক্যাশ',
    );
  });

  test('ক্লোজিং মোট: আদায়, খরচ, প্রত্যাশিত ক্যাশ ও অমিল', () {
    final closing = <String, String>{
      'opening-cash': '10000',
      'cash-collection': '50000',
      'mobile-bank': '20000',
      'kisti-collection': '15000',
      'partner-received': '25000',
      'expense': '5000',
      'supplier-payment': '10000',
      'cash-counted': '45000',
      'cash-book': '46000',
    };
    expect(totalCollection(closing), 110000);
    expect(totalOut(closing), 15000);
    // ওপেনিং ১০,০০০ + নগদ আদায় ৫০,০০০ - খরচ ৫,০০০ - সাপ্লায়ার ১০,০০০
    expect(expectedCash(closing), 45000);
    expect(cashDifference(closing), -1000);
  });

  test('অমিলের কারণসহ ক্লোজিং DayState-এ সংরক্ষিত থাকে', () {
    final state = DayState(
      closing: {'cash-diff-reason': '১০০০ টাকার নোট কম পাওয়া গেছে'},
      staffName: 'রহিম উদ্দিন',
      signed: true,
    );
    final restored = DayState.fromJson(state.toJson());
    expect(restored.closing['cash-diff-reason'],
        '১০০০ টাকার নোট কম পাওয়া গেছে');
    expect(restored.staffName, 'রহিম উদ্দিন');
    expect(restored.signed, isTrue);
  });

  test('সাপ্তাহিক চাবি: একই সপ্তাহের সোম-রবি এক, পরের সপ্তাহ আলাদা', () {
    final monday = DateTime(2026, 12, 7); // সোমবার
    final sunday = DateTime(2026, 12, 13); // রবিবার
    final nextMonday = DateTime(2026, 12, 14);
    expect(
      ChecklistStore.weeklyPeriodKey('samsung', monday),
      ChecklistStore.weeklyPeriodKey('samsung', sunday),
    );
    expect(
      ChecklistStore.weeklyPeriodKey('samsung', monday),
      isNot(ChecklistStore.weeklyPeriodKey('samsung', nextMonday)),
    );
    expect(
      ChecklistStore.weeklyPeriodKey('samsung', monday),
      isNot(ChecklistStore.weeklyPeriodKey('vivo', monday)),
    );
  });

  test('মাসিক চাবি: একই মাসে এক, পরের মাসে আলাদা', () {
    expect(
      ChecklistStore.monthlyPeriodKey('samsung', DateTime(2026, 12, 1)),
      ChecklistStore.monthlyPeriodKey('samsung', DateTime(2026, 12, 31)),
    );
    expect(
      ChecklistStore.monthlyPeriodKey('samsung', DateTime(2026, 12, 15)),
      isNot(ChecklistStore.monthlyPeriodKey('samsung', DateTime(2027, 1, 15))),
    );
  });
}
