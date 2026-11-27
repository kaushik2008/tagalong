import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../models/category.dart';
import '../theme.dart';
import 'buttons.dart';
import 'fields.dart';
import 'friend_picker.dart';
import 'pick_chip.dart';
import 'sheets.dart';

/// "How do you want to hear about outings?" (F11).
/// Text and call ask for a phone number, a one-time code and an opt-in.
/// Used during profile setup and in Settings.
class NotifyPreference extends StatefulWidget {
  const NotifyPreference({super.key});

  @override
  State<NotifyPreference> createState() => _NotifyPreferenceState();
}

class _NotifyPreferenceState extends State<NotifyPreference> {
  final _phone = TextEditingController();
  final _code = TextEditingController();

  /// The channel waiting on a confirmed phone number.
  NotifyChannel? _pending;
  bool _codeSent = false;
  bool _optIn = false;
  bool _busy = false;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Runs a step while the buttons are disabled.
  Future<bool> _run(Future<void> Function() step) async {
    setState(() => _busy = true);
    final ok = await tryRule(context, step);
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  Future<void> _choose(NotifyChannel channel) async {
    final repo = RepoScope.read(context);
    if (channel == NotifyChannel.app || repo.phoneVerified) {
      setState(() => _pending = null);
      await _run(() => repo.setNotifyChannel(channel));
    } else {
      setState(() => _pending = channel);
    }
  }

  Future<void> _sendCode() async {
    final repo = RepoScope.read(context);
    if (await _run(() => repo.startPhoneCheck(_phone.text)) && mounted) {
      setState(() => _codeSent = true);
    }
  }

  Future<void> _confirm() async {
    final repo = RepoScope.read(context);
    final ok = await _run(() async {
      await repo.verifyPhone(_phone.text, _code.text);
      await repo.setNotifyChannel(_pending!);
    });
    if (ok && mounted) {
      setState(() {
        _pending = null;
        _codeSent = false;
        _code.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final shown = _pending ?? repo.notifyChannel;
    final what = _pending == NotifyChannel.call ? 'calls' : 'texts';
    final phone = repo.phone;

    return Labeled(
      'How should we tell you about outings shared with you?',
      gap: 8,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in NotifyChannel.values)
                PickChip(
                  label: c.label,
                  selected: shown == c,
                  onTap: () => _choose(c),
                ),
            ],
          ),
          if (_pending != null) ...[
            const SizedBox(height: 14),
            AppTextField(
              label: 'Phone number',
              controller: _phone,
              hint: '(510) 555-0123',
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9()+\- ]')),
              ],
            ),
            const SizedBox(height: 10),
            if (!_codeSent)
              AppButton.smallSecondary(
                'Send code',
                onPressed: _busy ? null : _sendCode,
              )
            else ...[
              AppTextField(
                label: 'One-time code',
                controller: _code,
                hint: '6 digits',
                maxLength: 6,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              if (repo.isDemo) ...[
                const SizedBox(height: 6),
                Text(
                  'This is the demo, so no code is sent. Any 6 digits will work.',
                  style: AppText.caption,
                ),
              ],
              const SizedBox(height: 12),
              InkWell(
                onTap: () => setState(() => _optIn = !_optIn),
                borderRadius: BorderRadius.circular(6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CheckBox(checked: _optIn),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Send me $what when an outing is shared with me: one '
                        'per outing, with what, when and where. Reply STOP to '
                        'switch back to app notifications. If a host sends '
                        'from their own phone, they will see my number.',
                        style: AppText.caption
                            .copyWith(color: AppColors.textPrimary),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              AppButton.smallPrimary(
                'Confirm number',
                onPressed: _optIn && !_busy ? _confirm : null,
              ),
            ],
          ] else if (repo.phoneVerified && phone != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Phone confirmed, ending in '
                    '${phone.substring(phone.length - 4)}',
                    style: AppText.small,
                  ),
                ),
                TextAction(
                  'Remove',
                  onPressed: () => _run(repo.removePhone),
                ),
              ],
            ),
          ],
          if (shown != NotifyChannel.app) ...[
            const SizedBox(height: 10),
            Text(
              'Between 10 PM and 8 AM, texts and calls arrive as app '
              'notifications instead.',
              style: AppText.caption,
            ),
          ],
        ],
      ),
    );
  }
}
