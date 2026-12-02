import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models/app_user.dart';
import '../data/providers/lock_provider.dart';

/// ভূমিকা (Role) অনুযায়ী অনুমতি — UI-স্তরের গেট।
///
/// ⚠️ শুধু UI-স্তরের প্রয়োগ: বোতাম লুকানো/নিষ্ক্রিয় করা হয়,
/// যাতে স্টাফ ভুল করে বা সহজে কিছু মুছে না ফেলে। এটি
/// সার্ভার-মানের নিরাপত্তা নয় — ডাটাবেজে প্রতি-সারি ACL
/// নেই, তাই কোড হাতে পাওয়া দৃঢ়প্রতিজ্ঞ কেউ এই গেট
/// এড়িয়ে TrackerProvider-এর delete/remove মেথড সরাসরি
/// ডাকতে পারবে। আসল সুরক্ষা হলো ফোনটি বিশ্বস্ত হাতে
/// রাখা ও নিয়মিত ব্যাকআপ নেওয়া।
///
/// অনুমতির উৎস AppUser-এর getter (canDelete /
/// canBackupRestore / canManageUsers / canChangeSettings)।
/// বর্তমান ব্যবহারকারী না থাকলে (PIN সেট নেই, বা পুরোনো
/// একক PIN-এর ফলব্যাক পথে চলছে) একক-ব্যবহারকারীর
/// পুরোনো আচরণ ধরা হয় — সব অনুমতি আছে।
///
/// হেল্পারগুলো `listen: false`-এ পড়ে: ব্যবহারকারী বদলালে
/// LockProvider notify করে, আর app.dart LockProvider-কে
/// watch করে বলে পুরো ট্রি তখন আবার আঁকা হয় — তাই
/// build-এ পড়া মান সবসময় হালনাগাদ থাকে।
AppUser? _currentUser(BuildContext context) =>
    Provider.of<LockProvider>(context, listen: false).currentUser;

/// মুছতে পারবে কি না — অ্যাডমিন ও ম্যানেজার।
bool canCurrentUserDelete(BuildContext context) {
  final u = _currentUser(context);
  return u == null || u.canDelete;
}

/// ব্যবহারকারী যোগ/বদল/নিষ্ক্রিয় করতে পারবে কি না — শুধু অ্যাডমিন।
bool canCurrentUserManageUsers(BuildContext context) {
  final u = _currentUser(context);
  return u == null || u.canManageUsers;
}

/// ব্যাকআপ তৈরি / রিস্টোর করতে পারবে কি না — অ্যাডমিন ও ম্যানেজার।
bool canCurrentUserBackupRestore(BuildContext context) {
  final u = _currentUser(context);
  return u == null || u.canBackupRestore;
}

/// সেটিংস বদলাতে পারবে কি না — অ্যাডমিন ও ম্যানেজার।
bool canCurrentUserChangeSettings(BuildContext context) {
  final u = _currentUser(context);
  return u == null || u.canChangeSettings;
}

/// অনুমতি নেই — ছোট বাংলায় জানানো হয়।
void showNoPermissionMessage(BuildContext context, {String? message}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(message ??
          'অনুমতি নেই — এই কাজ শুধু অ্যাডমিন বা ম্যানেজার করতে পারবেন।'),
    ),
  );
}

/// মুছুন বোতাম (তালিকার সারিতে) — অনুমতি না থাকলে নিষ্ক্রিয়
/// থাকে, আর টুলটিপে বাংলায় কারণ দেখায়। Staff-এর ক্ষেত্রে
/// বোতাম চাপাই যায় না, তাই ভুলে মোছা হয় না।
class DeleteIconButton extends StatelessWidget {
  const DeleteIconButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'মুছুন',
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final canDelete = canCurrentUserDelete(context);
    return IconButton(
      icon: const Icon(Icons.delete_outline, color: Colors.red),
      tooltip: canDelete
          ? tooltip
          : 'মুছতে অ্যাডমিন বা ম্যানেজার হতে হবে',
      onPressed: canDelete ? onPressed : null,
    );
  }
}
