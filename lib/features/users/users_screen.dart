import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/database/app_database.dart';
import '../../data/models/app_user.dart';
import '../../data/providers/lock_provider.dart';
import '../../data/providers/tracker_provider.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/role_guard.dart';

/// ব্যবহারকারী পরিচালনা — শুধু অ্যাডমিনের জন্য (P2)।
///
/// - তালিকা: নাম, ভূমিকার ব্যাজ, কোন দোকানের (থাকলে),
///   বর্তমান ব্যবহারকারী ও নিষ্ক্রিয় চিহ্ন।
/// - যোগ: নাম, ভূমিকা (অ্যাডমিন/ম্যানেজার/স্টাফ), ৪ সংখ্যার
///   PIN, ঐচ্ছিক দোকান — LockProvider.createUser দিয়ে।
/// - ভূমিকা বদল / সক্রিয়-নিষ্ক্রিয়: AppDatabase.saveUser দিয়ে
///   (LockProvider-এ এখনো updateUser মেথড নেই — তাই সেভের
///   পর এই স্ক্রিনেই LockProvider.users তালিকাটি হালনাগাদ
///   করে notifyListeners ডাকা হয়; ভবিষ্যতে LockProvider-এ
///   updateUser/removeUser যোগ হলে এখান থেকে সেই মেথড
///   ডাকাই উচিত)।
/// - মুছে ফেলা: নিশ্চিতকরণসহ; শেষ অ্যাডমিন বা বর্তমানে
///   লগইন করা ব্যবহারকারীকে মোছা যায় না — বাংলায়
///   বাধা দেওয়া হয়।
///
/// ⚠️ অনুমতি প্রয়োগ UI-স্তরের (role_guard.dart দেখুন) —
/// ডাটাবেজে প্রতি-সারি ACL নেই।
class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});

  @override
  State<UsersScreen> createState() => _S();
}

class _S extends State<UsersScreen> {
  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// LockProvider.users তালিকায় একটি ব্যবহারকারীর নতুন মান
  /// বসায় — একই ব্যবহারকারী বর্তমান ব্যবহারকারী হলে
  /// currentUser-ও হালনাগাদ হয়। (updateUser মেথড না থাকায়
  /// এই অস্থায়ী পথ — উপরের নোট দেখুন।)
  void _applyUserUpdate(LockProvider lock, AppUser updated) {
    lock.users = [
      for (final u in lock.users) u.id == updated.id ? updated : u,
    ];
    if (lock.currentUser?.id == updated.id) {
      lock.currentUser = updated;
    }
    lock.notifyListeners();
  }

  void _applyUserRemoval(LockProvider lock, String id) {
    lock.users = lock.users.where((u) => u.id != id).toList();
    lock.notifyListeners();
  }

  /// শেষ সক্রিয় অ্যাডমিন কি না — শেষ অ্যাডমিনকে মুছলে বা
  /// নিষ্ক্রিয় করলে বা ভূমিকা নামিয়ে দিলে অ্যাপে আর কোনো
  /// অ্যাডমিন থাকবে না, তাই বাধা দিতে হয়।
  bool _isLastActiveAdmin(LockProvider lock, AppUser user) {
    if (user.role != Role.admin || !user.isActive) return false;
    final activeAdmins = lock.users
        .where((u) => u.isActive && u.role == Role.admin)
        .length;
    return activeAdmins <= 1;
  }

  String _shopName(TrackerProvider p, String? shopId) {
    if (shopId == null || shopId.isEmpty) return 'সব দোকান';
    final matches = p.shops.where((s) => s.id == shopId).toList();
    return matches.isEmpty ? 'সব দোকান' : matches.first.name;
  }

  Future<void> _openAdd() async {
    final lock = context.read<LockProvider>();
    final tracker = context.read<TrackerProvider>();
    final nameCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    var role = Role.staff;
    String? shopId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          title: const Text('নতুন ব্যবহারকারী'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'নাম',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<Role>(
                  value: role,
                  decoration: const InputDecoration(
                    labelText: 'ভূমিকা',
                    border: OutlineInputBorder(),
                  ),
                  items: Role.values
                      .map((r) => DropdownMenuItem(
                            value: r,
                            child: Text(r.labelBn),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => role = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pinCtrl,
                  keyboardType: TextInputType.number,
                  obscureText: true,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  decoration: const InputDecoration(
                    labelText: '৪ সংখ্যার PIN',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  value: shopId,
                  decoration: const InputDecoration(
                    labelText: 'দোকান (ঐচ্ছিক)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('সব দোকান'),
                    ),
                    ...tracker.shops.map((s) => DropdownMenuItem<String?>(
                          value: s.id,
                          child: Text(s.name),
                        )),
                  ],
                  onChanged: (v) => setDialogState(() => shopId = v),
                ),
                const SizedBox(height: 8),
                const Text(
                  'PIN মনে রাখতে হবে — ভুলে গেলে তা ফেরত পাওয়া '
                  'যাবে না।',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: const Text('বাতিল'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text('যোগ করুন'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final name = nameCtrl.text.trim();
    final pin = pinCtrl.text.trim();
    if (name.isEmpty) {
      _toast('নাম লিখতে হবে।');
      return;
    }
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      _toast('PIN অবশ্যই ঠিক ৪ সংখ্যার হতে হবে।');
      return;
    }
    try {
      final user = await lock.createUser(
        name: name,
        role: role,
        pin: pin,
        shopId: shopId,
      );
      await context
          .read<TrackerProvider>()
          .logAction('user', user.id, 'create', user.name);
      _toast('ব্যবহারকারী যোগ হয়েছে: $name (${role.labelBn})');
    } catch (e) {
      _toast(e is ArgumentError
          ? e.message
          : 'ব্যবহারকারী যোগ করা যায়নি — ডাটাবেজ খোলা যায়নি।');
    }
  }

  /// ভূমিকা বদল / সক্রিয়-নিষ্ক্রিয় / মুছে ফেলা — এক ডায়ালগে।
  Future<void> _openEdit(AppUser user) async {
    final lock = context.read<LockProvider>();
    var role = user.role;
    var isActive = user.isActive;
    final isSelf = lock.currentUser?.id == user.id;
    final result = await showDialog<String>(
      context: context,
      builder: (dCtx) => StatefulBuilder(
        builder: (dCtx, setDialogState) => AlertDialog(
          title: Text(user.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<Role>(
                value: role,
                decoration: const InputDecoration(
                  labelText: 'ভূমিকা',
                  border: OutlineInputBorder(),
                ),
                items: Role.values
                    .map((r) => DropdownMenuItem(
                          value: r,
                          child: Text(r.labelBn),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setDialogState(() => role = v);
                },
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('সক্রিয় ব্যবহারকারী'),
                subtitle: const Text(
                    'নিষ্ক্রিয় ব্যবহারকারী লক স্ক্রিনে দেখা যায় না'),
                value: isActive,
                onChanged: (v) => setDialogState(() => isActive = v),
              ),
              if (isSelf)
                const Text(
                  'নিজেকে মুছতে বা নিষ্ক্রিয় করতে পারবেন না।',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, null),
              child: const Text('বাতিল'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dCtx, 'delete'),
              child: const Text('মুছে ফেলুন',
                  style: TextStyle(color: AppColors.danger)),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dCtx, 'save'),
              child: const Text('সেভ করুন'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;

    if (result == 'delete') {
      await _deleteUser(user);
      return;
    }
    // সেভ: ভূমিকা নামিয়ে দেওয়া বা নিষ্ক্রিয় করা — শেষ
    // অ্যাডমিনের ক্ষেত্রে বাধা।
    if (user.role == Role.admin &&
        role != Role.admin &&
        _isLastActiveAdmin(lock, user)) {
      _toast('শেষ অ্যাডমিনের ভূমিকা বদলানো যাবে না — আগে আরেকজন '
          'অ্যাডমিন যোগ করুন।');
      return;
    }
    if (user.isActive && !isActive) {
      if (isSelf) {
        _toast('নিজেকে নিষ্ক্রিয় করা যাবে না।');
        return;
      }
      if (_isLastActiveAdmin(lock, user)) {
        _toast('শেষ অ্যাডমিনকে নিষ্ক্রিয় করা যাবে না — আগে আরেকজন '
            'অ্যাডমিন যোগ করুন।');
        return;
      }
    }
    if (role == user.role && isActive == user.isActive) return;
    final updated = user.copyWith(role: role, isActive: isActive);
    try {
      await AppDatabase.instance.saveUser(updated);
    } catch (_) {
      _toast('সেভ করা যায়নি — ডাটাবেজ খোলা যায়নি।');
      return;
    }
    _applyUserUpdate(lock, updated);
    await context.read<TrackerProvider>().logAction(
        'user', user.id, 'update', '${user.name} → ${role.labelBn}');
    _toast('সেভ হয়েছে: ${user.name} (${role.labelBn})');
  }

  Future<void> _deleteUser(AppUser user) async {
    final lock = context.read<LockProvider>();
    // বাধা ১: বর্তমানে লগইন করা ব্যবহারকারীকে মোছা যায় না।
    if (lock.currentUser?.id == user.id) {
      _toast('বর্তমানে লগইন করা ব্যবহারকারীকে মোছা যাবে না।');
      return;
    }
    // বাধা ২: শেষ অ্যাডমিনকে মোছা যায় না।
    if (_isLastActiveAdmin(lock, user)) {
      _toast('শেষ অ্যাডমিনকে মোছা যাবে না — আগে আরেকজন অ্যাডমিন '
          'যোগ করুন।');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('ব্যবহারকারী মুছে ফেলবেন?'),
        content: Text(
            '“${user.name}” (${user.role.labelBn}) মুছে যাবে। এই '
            'কাজ ফেরানো যাবে না।'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('মুছে ফেলুন'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AppDatabase.instance.deleteUser(user.id);
    } catch (_) {
      _toast('মোছা যায়নি — ডাটাবেজ খোলা যায়নি।');
      return;
    }
    _applyUserRemoval(lock, user.id);
    await context
        .read<TrackerProvider>()
        .logAction('user', user.id, 'delete', user.name);
    _toast('ব্যবহারকারী মুছে ফেলা হয়েছে: ${user.name}');
  }

  Color _roleColor(Role role) => switch (role) {
        Role.admin => AppColors.danger,
        Role.manager => AppColors.info,
        Role.staff => AppColors.success,
      };

  Color _roleSoft(Role role) => switch (role) {
        Role.admin => AppColors.primarySoft,
        Role.manager => AppColors.infoSoft,
        Role.staff => AppColors.successSoft,
      };

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<LockProvider>();
    final tracker = context.watch<TrackerProvider>();
    // শুধু অ্যাডমিন — অন্য কেউ খুললে "অনুমতি নেই"।
    // currentUser null হলে (PIN সেট নেই / পুরোনো একক PIN)
    // একক-ব্যবহারকারীর পুরোনো আচরণ: অনুমতি আছে।
    final isAdmin =
        lock.currentUser == null || lock.currentUser!.canManageUsers;
    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('ব্যবহারকারী')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline,
                    size: 48, color: AppColors.textSecondary),
                SizedBox(height: 16),
                Text(
                  'অনুমতি নেই',
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800),
                ),
                SizedBox(height: 8),
                Text(
                  'ব্যবহারকারী পরিচালনা শুধু অ্যাডমিন করতে পারবেন।',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final users = lock.users;
    return Scaffold(
      appBar: AppBar(title: const Text('ব্যবহারকারী')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        icon: const Icon(Icons.person_add_outlined),
        label: const Text('নতুন ব্যবহারকারী'),
      ),
      body: users.isEmpty
          ? const SizedBox(
              height: 300,
              child: EmptyState(
                title: 'কোনো ব্যবহারকারী নেই',
                subtitle: 'নিচের “নতুন ব্যবহারকারী” বোতাম চেপে '
                    'নাম, ভূমিকা ও ৪ সংখ্যার PIN দিয়ে যোগ করুন।',
                icon: Icons.people_outlined,
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'প্রতিটি ব্যবহারকারীর নিজের PIN থাকে। লক স্ক্রিনে '
                  'নাম বেছে PIN দিলেই ঢোকা যায়।',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                ...users.map((u) {
                  final isSelf = lock.currentUser?.id == u.id;
                  return Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: _roleSoft(u.role),
                        child: Text(
                          u.name.isEmpty ? '?' : u.name.trim()[0],
                          style: TextStyle(
                            color: _roleColor(u.role),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(u.name,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _roleSoft(u.role),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              u.role.labelBn,
                              style: TextStyle(
                                color: _roleColor(u.role),
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        '${_shopName(tracker, u.shopId)}'
                        '${isSelf ? ' • বর্তমান ব্যবহারকারী' : ''}'
                        '${u.hasPin ? '' : ' • PIN নেই'}'
                        '${u.isActive ? '' : ' • নিষ্ক্রিয়'}',
                      ),
                      trailing: const Icon(Icons.chevron_right,
                          color: AppColors.textSecondary),
                      onTap: () => _openEdit(u),
                    ),
                  );
                }),
                const SizedBox(height: 80),
              ],
            ),
    );
  }
}
