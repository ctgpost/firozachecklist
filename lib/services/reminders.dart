import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// দৈনিক রিমাইন্ডার — শুধু ফোনে (Android/iOS), লোকাল নোটিফিকেশন।
///
/// ওয়েবে কিছুই করা হয় না — ওয়েবে flutter_local_notifications-এর
/// কোনো বাস্তব কাজ নেই, তাই kIsWeb হলে সব মেথড চুপচাপ ফেরত যায়;
/// ওয়েব বিল্ড ভাঙবে না। অনুমতি না পেলেও অ্যাপ ক্র্যাশ করে না —
/// সব কল try/catch-এর ভেতরে।
class ReminderService {
  ReminderService._();

  static final ReminderService instance = ReminderService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  /// প্রতিদিনের রিমাইন্ডারের সময়: সকাল ৯টা (খোলার সময়) ও রাত ৮টা
  /// (ক্লোজিংয়ের সময়)।
  static const List<(int, int, String, String)> dailyReminders = [
    (9, 0, 'দিন শুরু করুন',
        'ফিরোজা চেকলিস্ট: আজকের ওপেনিং ক্যাশ ও স্টক মিলিয়ে দিন শুরু করুন।'),
    (20, 0, 'দিনের হিসাব বন্ধ করুন',
        'ফিরোজা চেকলিস্ট: ক্যাশ গণনা ও ক্লোজিং ফরম শেষ করে মালিককে সারসংক্ষেপ পাঠান।'),
  ];

  Future<void> init() async {
    if (kIsWeb) return;
    if (_initialized) return;
    try {
      tz.initializeTimeZones();
      tz.setLocalLocation(tz.getLocation('Asia/Dhaka'));
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(
        const InitializationSettings(android: android, iOS: ios),
      );
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  /// Android 13+ -এ নোটিফিকেশনের অনুমতি চাওয়া — না দিলেও সমস্যা নেই।
  Future<void> requestPermission() async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (_) {}
  }

  /// রিমাইন্ডার চালু/বন্ধ করা। চালু হলে প্রতিদিন ৯টা ও রাত ৮টায়
  /// নোটিফিকেশন বসে; বন্ধ হলে সব বাতিল হয়।
  Future<void> setEnabled(bool enabled) async {
    if (kIsWeb) return;
    await init();
    if (!_initialized) return;
    try {
      if (!enabled) {
        await _plugin.cancelAll();
        return;
      }
      await requestPermission();
      await _plugin.cancelAll();
      var id = 0;
      for (final (hour, minute, title, body) in dailyReminders) {
        id++;
        await _plugin.zonedSchedule(
          id,
          title,
          body,
          nextDailyReminder(hour: hour, minute: minute, now: DateTime.now()),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'firoza_daily',
              'দৈনিক চেকলিস্ট',
              channelDescription: 'সকাল ও রাতের চেকলিস্ট রিমাইন্ডার',
              importance: Importance.defaultImportance,
            ),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      }
    } catch (_) {}
  }
}

/// পরের রিমাইন্ডারের সময় — pure function, পরীক্ষা করা যায়।
/// আজকের ওই সময় পেরিয়ে গেলে আগামীকালের ওই সময়।
tz.TZDateTime nextDailyReminder({
  required int hour,
  required int minute,
  required DateTime now,
}) {
  final location = tz.local;
  var scheduled = tz.TZDateTime(location, now.year, now.month, now.day, hour, minute);
  if (!scheduled.isAfter(now)) {
    scheduled = scheduled.add(const Duration(days: 1));
  }
  return scheduled;
}
