import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/app_user.dart';
import '../../data/providers/lock_provider.dart';

/// PIN স্ক্রিনে কী কাজ হচ্ছে।
enum LockMode {
  /// অ্যাপ খুলতে পিন দিয়ে আনলক (app.dart-এ হোম হিসেবে দেখায়)।
  unlock,

  /// প্রথমবার নতুন পিন সেট করা (দুই ধাপে: পিন + নিশ্চিতকরণ)।
  setup,

  /// সেটিংস থেকে PIN বদল/সরানোর আগে বর্তমান পিন যাচাই।
  verify,

  /// যাচাই হয়ে গেলে নতুন পিন বসানো (এক ধাপে)।
  change,
}

/// ৪ সংখ্যার PIN লেখার স্ক্রিন — ৪টি আলাদা ঘর, সংখ্যা কিবোর্ড।
///
/// ফেরত মান (Navigator.pop):
/// - [LockMode.unlock] / [LockMode.setup] / [LockMode.change]:
///   সফল হলে `true`, বাতিল করলে `false`/`null`।
/// - [LockMode.verify]: সফল হলে যাচাই হওয়া PIN স্ট্রিংটি নিজেই
///   (যাতে ডাককারী সেটিংস স্ক্রিন সেটি `LockProvider.removePin` /
///   `changePin`-এ পাঠাতে পারে), বাতিল করলে `null`।
/// - unlock মোডে স্ক্রিনটি app.dart-এর হোম হয় — তখন pop করার মতো
///   কিছু থাকে না, সফল হলে প্রোভাইডারের `unlocked = true` দেখে
///   app.dart নিজেই ট্যাবগুলো দেখিয়ে দেয়।
///
/// ভুলে যাওয়া পিন ফেরত পাওয়ার কোনো উপায় নেই — স্ক্রিনে শুধু
/// ব্যাখ্যামূলক লেখা আছে, ডেটা মুছে ফেলার কোনো রিসেট নেই।
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, this.mode = LockMode.unlock});

  final LockMode mode;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _controllers =
      List<TextEditingController>.generate(4, (_) => TextEditingController());
  final _focusNodes =
      List<FocusNode>.generate(4, (_) => FocusNode());

  String? _error;
  bool _busy = false;

  /// ব্যবহারকারী বাছাই (unlock মোডে একাধিক সক্রিয় ব্যবহারকারী
  /// থাকলে) — লক স্ক্রিনের পিকারে যাকে বাছা হয়, তার PIN-ই
  /// যাচাই হয়। null মানে এখনো বাছা হয়নি — তখন বর্তমান
  /// ব্যবহারকারী (বা প্রথম সক্রিয় ব্যবহারকারী) ধরা হয়।
  AppUser? _selectedUser;

  /// setup মোডে প্রথম ধাপের পিন (দ্বিতীয় ধাপে মিলিয়ে দেখা হয়)।
  String? _firstPin;

  bool get _isConfirmStep =>
      widget.mode == LockMode.setup && _firstPin != null;

  bool get _canCancel => widget.mode != LockMode.unlock;

  String get _title {
    switch (widget.mode) {
      case LockMode.unlock:
        return 'পিন দিন';
      case LockMode.setup:
        return 'নতুন পিন সেট করুন';
      case LockMode.verify:
        return 'বর্তমান পিন দিন';
      case LockMode.change:
        return 'নতুন পিন দিন';
    }
  }

  String get _subtitle {
    switch (widget.mode) {
      case LockMode.unlock:
        return 'অ্যাপ খুলতে আপনার ৪ সংখ্যার পিন দিন';
      case LockMode.setup:
        return _isConfirmStep
            ? 'নিশ্চিত করতে পিনটি আবার দিন'
            : '৪ সংখ্যার একটি পিন বেছে নিন — এটি মনে রাখবেন';
      case LockMode.verify:
        return 'এগিয়ে যেতে আপনার বর্তমান পিন দিন';
      case LockMode.change:
        return '৪ সংখ্যার নতুন পিন দিন';
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  String get _pin => _controllers.map((c) => c.text).join();

  void _clear() {
    for (final c in _controllers) {
      c.clear();
    }
    if (mounted) _focusNodes.first.requestFocus();
  }

  void _onDigitChanged(int index, String value) {
    setState(() => _error = null);
    if (value.isNotEmpty) {
      if (index < 3) {
        _focusNodes[index + 1].requestFocus();
      } else {
        _focusNodes[index].unfocus();
        _attempt();
      }
    } else if (index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  /// সফল হলে ডাককারীকে ফেরত জানায়; হোম হিসেবে খোলা থাকলে
  /// (pop করার মতো কিছু নেই) কিছু করে না — প্রোভাইডারের
  /// `unlocked` দেখে app.dart নিজেই ট্যাব দেখিয়ে দেবে।
  void _succeed(Object result) {
    if (!mounted) return;
    if (Navigator.canPop(context)) {
      Navigator.pop(context, result);
    }
  }

  Future<void> _attempt() async {
    final pin = _pin;
    if (pin.length != 4 || _busy) return;
    setState(() => _busy = true);
    final lock = context.read<LockProvider>();
    try {
      switch (widget.mode) {
        case LockMode.setup:
          if (!_isConfirmStep) {
            // প্রথম ধাপ: পিনটি রেখে নিশ্চিতকরণের ধাপে যাওয়া।
            setState(() {
              _firstPin = pin;
              _error = null;
            });
            _clear();
            return;
          }
          if (pin != _firstPin) {
            setState(() {
              _error = 'পিন দুটি মেলেনি — আবার চেষ্টা করুন';
              _firstPin = null;
            });
            _clear();
            return;
          }
          await lock.setPin(pin);
          _succeed(true);
        case LockMode.change:
          await lock.setPin(pin);
          _succeed(true);
        case LockMode.unlock:
        case LockMode.verify:
          // একাধিক সক্রিয় ব্যবহারকারী থাকলে (unlock মোডে)
          // বাছা ব্যবহারকারীর PIN-ই যাচাই হয় — verifyPinFor।
          // একজন মাত্র ব্যবহারকারী থাকলে আগের মতোই
          // বর্তমান ব্যবহারকারীর PIN যাচাই হয় (verifyPin)।
          final active = lock.users.where((u) => u.isActive).toList();
          AppUser? target;
          if (widget.mode == LockMode.unlock && active.length > 1) {
            target = _selectedUser ?? lock.currentUser ?? active.first;
            if (!active.any((u) => u.id == target!.id)) {
              target = active.first;
            }
          }
          final ok = target != null
              ? await lock.verifyPinFor(target, pin)
              : await lock.verifyPin(pin);
          if (!ok) {
            setState(() => _error = 'ভুল পিন — আবার চেষ্টা করুন');
            _clear();
            return;
          }
          // verify মোডে যাচাই হওয়া PIN-টিই ফেরত যায়, যাতে
          // সেটিংস স্ক্রিন removePin/changePin-এ পাঠাতে পারে।
          _succeed(widget.mode == LockMode.verify ? pin : true);
      }
    } on ArgumentError catch (e) {
      setState(() => _error = e.message);
      _clear();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showForgotPinHelp() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PIN ভুলে গেছেন?'),
        content: const Text(
          'PIN ভুলে গেলে তা কোনোভাবে ফেরত পাওয়া যাবে না — '
          'অ্যাপে PIN রিসেট বা ডেটা মুছে ফেলার কোনো ব্যবস্থা নেই।\n\n'
          'আগের নেওয়া ব্যাকআপ ফাইল (.json) থাকলে সেই ব্যাকআপ থেকে '
          'ডেটা রিস্টোর করা যায়। তাই নিয়মিত ব্যাকআপ নিয়ে ফোনের '
          'বাইরে (Drive/ইমেইল) রেখে দিন।',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('বুঝেছি'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // একাধিক সক্রিয় ব্যবহারকারী থাকলে (শুধু unlock মোডে)
    // PIN দেওয়ার আগে নাম বেছে নিতে হয় — একজন মাত্র থাকলে
    // আগের মতোই সরাসরি PIN চাওয়া হয়।
    final lock = context.watch<LockProvider>();
    final activeUsers =
        lock.users.where((u) => u.isActive).toList();
    final showPicker =
        widget.mode == LockMode.unlock && activeUsers.length > 1;
    final selectedUser = showPicker
        ? (_selectedUser ?? lock.currentUser ?? activeUsers.first)
        : null;
    final pickerUser = showPicker &&
            selectedUser != null &&
            activeUsers.any((u) => u.id == selectedUser.id)
        ? selectedUser
        : (showPicker ? activeUsers.first : null);
    return PopScope(
      canPop: _canCancel,
      child: Scaffold(
        appBar: _canCancel
            ? AppBar(
                leading: IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.pop(context, false),
                ),
              )
            : null,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: AppSpacing.page,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Icon(
                      Icons.lock_rounded,
                      size: 40,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(_title, style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 6),
                  Text(
                    _subtitle,
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  if (showPicker) ...[
                    const Text(
                      'ব্যবহারকারী বেছে নিন',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: activeUsers.map((u) {
                        final selected = u.id == pickerUser?.id;
                        return ChoiceChip(
                          label: Text('${u.name} • ${u.role.labelBn}'),
                          selected: selected,
                          onSelected: (_) {
                            // বাছা ব্যবহারকারীই বর্তমান হয় —
                            // PIN না থাকলে switchUser-ই আনলক করে
                            // দেয়, থাকলে তার PIN চাওয়া হয়।
                            setState(() {
                              _selectedUser = u;
                              _error = null;
                            });
                            context.read<LockProvider>().switchUser(u);
                            _clear();
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 20),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(4, (i) => _pinBox(i)),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    height: 20,
                    child: _error == null
                        ? null
                        : Text(
                            _error!,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: CircularProgressIndicator(),
                    ),
                  const SizedBox(height: 12),
                  if (widget.mode == LockMode.unlock ||
                      widget.mode == LockMode.verify)
                    TextButton(
                      onPressed: _showForgotPinHelp,
                      child: const Text('PIN ভুলে গেছেন?'),
                    ),
                  if (widget.mode == LockMode.setup)
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        'পিনটি মনে রাখুন — ভুলে গেলে তা ফেরত '
                        'পাওয়া যাবে না, শুধু ব্যাকআপ থেকে ডেটা '
                        'রিস্টোর করা যাবে।',
                        style: TextStyle(color: AppColors.textSecondary),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _pinBox(int index) {
    final filled = _controllers[index].text.isNotEmpty;
    return Container(
      width: 56,
      height: 64,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      child: Focus(
        // খালি ঘরে ব্যাকস্পেস চাপলে আগের ঘরে ফেরত যাওয়া।
        onKeyEvent: (node, event) {
          if (event is KeyDownEvent &&
              event.logicalKey == LogicalKeyboardKey.backspace &&
              _controllers[index].text.isEmpty &&
              index > 0) {
            _focusNodes[index - 1].requestFocus();
            _controllers[index - 1].clear();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: TextField(
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          autofocus: index == 0,
          enabled: !_busy,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          obscureText: true,
          obscuringCharacter: '•',
          style: const TextStyle(
              fontSize: 26, fontWeight: FontWeight.w700),
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(1),
          ],
          decoration: InputDecoration(
            counterText: '',
            contentPadding: EdgeInsets.zero,
            filled: true,
            fillColor: filled
                ? AppColors.primarySoft
                : AppColors.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: filled
                    ? AppColors.primary
                    : AppColors.border,
                width: filled ? 1.6 : 1,
              ),
            ),
          ),
          onChanged: (v) => _onDigitChanged(index, v),
        ),
      ),
    );
  }
}
