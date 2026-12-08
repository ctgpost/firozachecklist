import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:signature/signature.dart';

import '../data/checklist_data.dart';
import '../services/store.dart';

/// হাতে আঁকা সইয়ের ঘর — একটা ভূমিকার জন্য।
///
/// সই আঁকা হলে 'সই সংরক্ষণ' চাপলে PNG হিসেবে সংরক্ষিত হয় (base64)।
/// সই বেশি বড় হলে (capSignaturePng-এর সীমা) সংরক্ষণ হয় না —
/// তখন ছোট করে আবার আঁকতে বলা হয়। আগে সংরক্ষিত সই থাকলে ছবি
/// দেখায়, আর 'নতুন করে আঁকুন' চাপলে আবার আঁকা যায়।
class SignaturePadField extends StatefulWidget {
  const SignaturePadField({
    super.key,
    required this.store,
    required this.dateKey,
    required this.branch,
    required this.role,
  });

  final ChecklistStore store;
  final String dateKey;
  final Branch branch;
  final Role role;

  @override
  State<SignaturePadField> createState() => _SignaturePadFieldState();
}

class _SignaturePadFieldState extends State<SignaturePadField> {
  late final SignatureController _controller;
  bool _drawing = false;

  @override
  void initState() {
    super.initState();
    _controller = SignatureController(
      penStrokeWidth: 3,
      penColor: Colors.black,
      exportBackgroundColor: Colors.white,
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_controller.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('আগে সই আঁকুন।')),
      );
      return;
    }
    final bytes = await _controller.toPngBytes();
    if (bytes == null) return;
    final saved = await widget.store.setSignature(
      widget.dateKey,
      widget.branch.id,
      widget.role,
      base64Encode(bytes),
    );
    if (!mounted) return;
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('সইটি বড় হয়েছে — ছোট করে আবার আঁকুন।'),
        ),
      );
      return;
    }
    setState(() => _drawing = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('সই সংরক্ষণ হয়েছে।')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.store.getDay(
      widget.dateKey,
      widget.branch.id,
      widget.role,
    );
    final saved = state.signaturePng;
    Uint8List? savedBytes;
    if (saved.isNotEmpty) {
      try {
        savedBytes = base64Decode(saved);
      } catch (_) {
        savedBytes = null;
      }
    }

    if (savedBytes != null && !_drawing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 90,
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(8),
              color: Colors.white,
            ),
            child: Image.memory(savedBytes, fit: BoxFit.contain),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => setState(() => _drawing = true),
                icon: const Icon(Icons.edit, size: 18),
                label: const Text('নতুন করে আঁকুন'),
              ),
              TextButton.icon(
                onPressed: () async {
                  await widget.store.clearSignature(
                    widget.dateKey,
                    widget.branch.id,
                    widget.role,
                  );
                  if (mounted) setState(() {});
                },
                icon: const Icon(Icons.delete_outline, size: 18),
                label: const Text('সই মুছুন'),
              ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 160,
          decoration: BoxDecoration(
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(8),
            color: Colors.white,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Signature(
              controller: _controller,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.check, size: 18),
              label: const Text('সই সংরক্ষণ'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () {
                _controller.clear();
                setState(() => _drawing = false);
              },
              icon: const Icon(Icons.clear, size: 18),
              label: const Text('মুছে আবার আঁকুন'),
            ),
          ],
        ),
      ],
    );
  }
}
