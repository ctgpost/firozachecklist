import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../data/checklist_data.dart';
import 'store.dart';

/// PDF রিপোর্টের জন্য একদিনের এক শাখার সব তথ্য — শুধু তথ্য, কোনো
/// UI নেই। buildDailyReportPdf() এই তথ্য থেকে PDF বানায়, তাই
/// পরীক্ষায় সরাসরি তথ্য দিয়ে PDF বানিয়ে যাচাই করা যায়।
class RoleReport {
  const RoleReport({
    required this.role,
    required this.name,
    required this.done,
    required this.total,
    required this.signed,
    this.signaturePng,
  });

  final Role role;

  /// ওই দিন ওই ভূমিকার কাজ যিনি করেছেন, তাঁর নাম (খালি হতে পারে)।
  final String name;
  final int done;
  final int total;
  final bool signed;

  /// হাতে আঁকা সইয়ের PNG বাইট (না থাকলে null)।
  final Uint8List? signaturePng;
}

class DailyReportData {
  const DailyReportData({
    required this.branchLabel,
    required this.dateLabel,
    required this.roles,
    required this.closing,
    required this.closingNote,
    required this.flags,
  });

  final String branchLabel;
  final String dateLabel;
  final List<RoleReport> roles;

  /// ক্লোজিং ফরমের ঘর: field id -> লেখা মান।
  final Map<String, String> closing;
  final String closingNote;

  /// ওই দিন জানানো লাল সংকেত।
  final List<String> flags;
}

/// সংরক্ষিত তথ্য (store) থেকে একদিনের রিপোর্টের তথ্য সাজানো।
DailyReportData dailyReportFromStore(
  ChecklistStore store,
  String dateKey,
  String dateLabel,
  Branch branch,
) {
  final roles = Role.values.map((role) {
    final state = store.getDay(dateKey, branch.id, role);
    final all = [...role.items, ...state.customItems];
    final done = all.where((e) => state.done.contains(e.id)).length;
    Uint8List? signature;
    if (state.signaturePng.isNotEmpty) {
      try {
        signature = base64Decode(state.signaturePng);
      } catch (_) {
        signature = null;
      }
    }
    return RoleReport(
      role: role,
      name: state.staffName,
      done: done,
      total: all.length,
      signed: state.signed,
      signaturePng: signature,
    );
  }).toList();

  final accountantState = store.getDay(dateKey, branch.id, Role.accountant);
  return DailyReportData(
    branchLabel: branch.label,
    dateLabel: dateLabel,
    roles: roles,
    closing: Map<String, String>.from(accountantState.closing),
    closingNote: accountantState.closingNote,
    flags: store.getReportedFlags(dateKey, branch.id),
  );
}

/// PDF-এ ব্যবহারের জন্য Hind Siliguri ফন্টের বাইট পড়া।
/// (Helvetica দিয়ে বাংলা লেখা যায় না — বাংলা ফন্টই লাগে।)
Future<(Uint8List, Uint8List)> loadReportFonts() async {
  final regular = await rootBundle.load('assets/fonts/HindSiliguri-Regular.ttf');
  final bold = await rootBundle.load('assets/fonts/HindSiliguri-Bold.ttf');
  return (
    regular.buffer.asUint8List(),
    bold.buffer.asUint8List(),
  );
}

/// দৈনিক রিপোর্টের PDF বানানো — তথ্য + ফন্ট দিলেই PDF বাইট ফেরত যায়।
/// ফন্ট না দিলে Helvetica ব্যবহার হয় (তখন বাংলা ভেঙে যাবে)।
Future<Uint8List> buildDailyReportPdf(
  DailyReportData data, {
  required Uint8List fontRegular,
  required Uint8List fontBold,
}) async {
  final base = pw.Font.ttf(
    fontRegular.buffer.asByteData(
      fontRegular.offsetInBytes,
      fontRegular.lengthInBytes,
    ),
  );
  final bold = pw.Font.ttf(
    fontBold.buffer.asByteData(
      fontBold.offsetInBytes,
      fontBold.lengthInBytes,
    ),
  );

  final difference = cashDifference(data.closing);
  final diffReason = (data.closing['cash-diff-reason'] ?? '').trim();

  String closingValue(ClosingField field) {
    final raw = (data.closing[field.id] ?? '').trim();
    if (raw.isEmpty) return '—';
    if (field.isMoney) return formatTaka(parseAmount(raw));
    return raw;
  }

  final doc = pw.Document();
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      theme: pw.ThemeData.withFont(base: base, bold: bold),
      header: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'ফিরোজা এন্টারপ্রাইজ — দৈনিক রিপোর্ট',
            style: pw.TextStyle(font: bold, fontSize: 18),
          ),
          pw.Text('${data.branchLabel} • ${data.dateLabel}'),
          pw.Divider(),
        ],
      ),
      build: (context) => [
        pw.Text('ভূমিকা অনুযায়ী অগ্রগতি',
            style: pw.TextStyle(font: bold, fontSize: 14)),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(),
          columnWidths: const {
            0: pw.FlexColumnWidth(2),
            1: pw.FlexColumnWidth(2),
            2: pw.FlexColumnWidth(1),
            3: pw.FlexColumnWidth(1),
          },
          children: [
            pw.TableRow(
              children: [
                _cell('ভূমিকা', bold: true),
                _cell('নাম', bold: true),
                _cell('অগ্রগতি', bold: true),
                _cell('সই', bold: true),
              ],
            ),
            ...data.roles.map(
              (r) => pw.TableRow(
                children: [
                  _cell(r.role.title),
                  _cell(r.name.trim().isEmpty ? '—' : r.name.trim()),
                  _cell('${r.done}/${r.total}'),
                  _cell(r.signed ? 'হ্যাঁ' : 'না'),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 16),
        pw.Text('দৈনিক ক্লোজিং', style: pw.TextStyle(font: bold, fontSize: 14)),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder.all(),
          columnWidths: const {
            0: pw.FlexColumnWidth(3),
            1: pw.FlexColumnWidth(2),
          },
          children: [
            ...closingFields.map(
              (field) => pw.TableRow(
                children: [
                  _cell(field.label),
                  _cell(closingValue(field)),
                ],
              ),
            ),
            pw.TableRow(
              children: [
                _cell('মোট আদায়', bold: true),
                _cell(formatTaka(totalCollection(data.closing)), bold: true),
              ],
            ),
            pw.TableRow(
              children: [
                _cell('মোট খরচ', bold: true),
                _cell(formatTaka(totalOut(data.closing)), bold: true),
              ],
            ),
            pw.TableRow(
              children: [
                _cell('প্রত্যাশিত হাতে ক্যাশ', bold: true),
                _cell(formatTaka(expectedCash(data.closing)), bold: true),
              ],
            ),
            pw.TableRow(
              children: [
                _cell('ক্যাশ অমিল', bold: true),
                _cell(formatTaka(difference), bold: true),
              ],
            ),
          ],
        ),
        if (difference != 0 && diffReason.isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Text('অমিলের কারণ: $diffReason',
              style: pw.TextStyle(font: bold)),
        ],
        if (data.closingNote.trim().isNotEmpty) ...[
          pw.SizedBox(height: 8),
          pw.Text('ব্যতিক্রম ও আগামীকালের কাজ:',
              style: pw.TextStyle(font: bold)),
          pw.Text(data.closingNote.trim()),
        ],
        if (data.flags.isNotEmpty) ...[
          pw.SizedBox(height: 16),
          pw.Text('জানানো লাল সংকেত (${data.flags.length}টি)',
              style: pw.TextStyle(font: bold, fontSize: 14)),
          pw.SizedBox(height: 6),
          ...data.flags.map((f) => pw.Bullet(text: f)),
        ],
        pw.SizedBox(height: 16),
        pw.Text('সই', style: pw.TextStyle(font: bold, fontSize: 14)),
        pw.SizedBox(height: 6),
        ...data.roles.map((r) {
          final name = r.name.trim().isEmpty ? '(নাম নেই)' : r.name.trim();
          return pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 10),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(child: pw.Text('${r.role.title}: $name')),
                if (r.signaturePng != null)
                  pw.Image(
                    pw.MemoryImage(r.signaturePng!),
                    width: 90,
                    height: 36,
                    fit: pw.BoxFit.contain,
                  )
                else
                  pw.Text(r.signed ? '(সই হয়েছে)' : '(সই হয়নি)'),
              ],
            ),
          );
        }),
      ],
    ),
  );
  return doc.save();
}

pw.Widget _cell(String text, {bool bold = false}) => pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        style: pw.TextStyle(fontWeight: bold ? pw.FontWeight.bold : null),
      ),
    );
