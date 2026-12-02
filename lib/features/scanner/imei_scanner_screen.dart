// IMEI স্ক্যানার — ক্যামেরা দিয়ে ফোনের বাক্স/স্টিকারের
// বারকোড স্ক্যান করে IMEI নম্বর নেওয়া হয়।
//
// ব্যবহারের ধারা (user flow):
//   ১. স্টক-ইন / বিক্রি / কিস্তি-বিক্রি ফর্মে IMEI ঘরের পাশের
//      "স্ক্যান করুন" বোতাম চাপলে এই স্ক্রিন খোলে।
//   ২. ক্যামেরা বারকোডের দিকে ধরলে স্ক্যান হয়; বৈধ ১৫ সংখ্যার
//      IMEI পাওয়া গেলে স্ক্রিনটি বন্ধ হয়ে IMEI ঘরে নম্বরটি
//      বসে যায়, আর ফর্মের আগের ডুপ্লিকেট যাচাইও চলে
//      (ডুপ্লিকেট হলে হাতে লেখা ডুপ্লিকেটের মতোই ভুল দেখায়)।
//   ৩. স্ক্যান করা কোড ১৫ সংখ্যার IMEI না হলে (যেমন অন্য
//      বারকোড) বাংলা ভুল বার্তা দেখিয়ে স্ক্যান চালু থাকে —
//      আবার চেষ্টা করা যায়।
//   ৪. ক্যামেরার অনুমতি না থাকলে (বা বন্ধ থাকলে) বাংলা
//      নির্দেশনা দেখায়: ফোনের Settings থেকে এই অ্যাপের
//      ক্যামেরা অনুমতি চালু করতে হবে — কোনো নতুন প্যাকেজ
//      ছাড়াই, শুধু mobile_scanner-এর নিজের errorBuilder দিয়ে।
//   ৫. "হাতে লিখুন" চাপলে স্ক্যানার বন্ধ হয়ে ফর্মে ফেরা যায়,
//      IMEI হাতে লিখতে হয়।
//
// যাচাই: lib/core/utils/imei.dart-এর isValidImei /
// imeiError-ই ব্যবহার করা হয় — এখানে নতুন যাচাই-নিয়ম
// লেখা হয়নি। ডুপ্লিকেট যাচাই এই স্ক্রিন করে না; সেটা
// ফর্মের _save()-এর পুরোনো নিয়মেই হয়।
// নির্ভরতা: mobile_scanner (pubspec-এ অন্য ওয়ার্কার যোগ
// করে — এখানে শুধু import ধরা হয়েছে)।

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/utils/imei.dart';

/// ক্যামেরা স্ক্যানার — বৈধ IMEI পেলে সেই নম্বর (String)
/// দিয়ে pop করে; বাতিল/হাতে-লেখা হলে null দিয়ে pop করে।
class ImeiScannerScreen extends StatefulWidget {
  const ImeiScannerScreen({super.key});

  @override
  State<ImeiScannerScreen> createState() => _S();
}

class _S extends State<ImeiScannerScreen> {
  /// একই কোড দুবার প্রসেস হওয়া ঠেকায় (onDetect বারবার
  /// ডাকতে পারে — একবার বৈধ IMEI পেলেই pop)।
  bool _handled = false;

  /// ভুল (IMEI নয় এমন) কোডে বারবার একই স্ন্যাকবার না
  /// দেখাতে শেষ ভুল কোড ও সময় মনে রাখা হয়।
  String? _lastInvalid;
  DateTime? _lastInvalidAt;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    final raw = capture.barcodes.firstOrNull?.rawValue?.trim();
    if (raw == null || raw.isEmpty) return;

    if (isValidImei(raw)) {
      _handled = true;
      if (mounted) Navigator.pop(context, raw);
      return;
    }

    // IMEI নয় — ভুল জানিয়ে স্ক্যান চালু রাখা হয়।
    final now = DateTime.now();
    final sameAsLast = raw == _lastInvalid;
    final tooSoon = _lastInvalidAt != null &&
        now.difference(_lastInvalidAt!).inMilliseconds < 2000;
    if (sameAsLast && tooSoon) return;
    _lastInvalid = raw;
    _lastInvalidAt = now;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          imeiError(raw) ?? 'এটি বৈধ IMEI নয় — আবার স্ক্যান করুন',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// ক্যামেরা খোলা না গেলে (অনুমতি নেই / অন্য সমস্যা)।
  /// permission_handler বা url_launcher — কোনো নতুন
  /// প্যাকেজ ছাড়াই mobile_scanner-এর errorBuilder দিয়েই
  /// দেখানো হয়।
  Widget _errorView(BuildContext context, MobileScannerException error) {
    final denied =
        error.errorCode == MobileScannerErrorCode.permissionDenied;
    return Scaffold(
      appBar: AppBar(title: const Text('IMEI স্ক্যান')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.no_photography_outlined, size: 64),
            const SizedBox(height: 16),
            Text(
              denied
                  ? 'ক্যামেরার অনুমতি দেওয়া হয়নি'
                  : 'ক্যামেরা খোলা যায়নি',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            Text(
              denied
                  ? 'IMEI স্ক্যান করতে ক্যামেরা লাগবে। ফোনের '
                      'Settings → Apps → Firoza Incentive Tracker → '
                      'Permissions → Camera-তে গিয়ে ক্যামেরার '
                      'অনুমতি চালু করুন, তারপর আবার চেষ্টা করুন।'
                  : 'ক্যামেরা খুলতে সমস্যা হয়েছে। অন্য কোনো অ্যাপ '
                      'ক্যামেরা ব্যবহার করছে কি না দেখে আবার '
                      'চেষ্টা করুন।',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('বন্ধ করুন'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('IMEI স্ক্যান করুন'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('হাতে লিখুন'),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: _onDetect,
            errorBuilder: _errorView,
          ),
          // স্ক্যানের লক্ষ্য-ঘর (শুধু দেখার জন্য)।
          Center(
            child: Container(
              width: 260,
              height: 140,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(16),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 32,
            child: Column(
              children: [
                const Text(
                  'ফোনের বাক্স/স্টিকারের বারকোডটি ঘরের ভেতরে ধরুন',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    shadows: [
                      Shadow(blurRadius: 4, color: Colors.black54),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.tonal(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('হাতে লিখুন'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
