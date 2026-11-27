import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'avatar.dart';
import 'buttons.dart';
import 'fields.dart';

/// The specific-friends picker sheet from the post form (F10).
/// Returns the chosen friend ids, or null if the sheet was dismissed.
Future<Set<String>?> showFriendPicker(
  BuildContext context, {
  required Set<String> selected,
}) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _FriendPicker(initial: selected),
  );
}

class _FriendPicker extends StatefulWidget {
  const _FriendPicker({required this.initial});
  final Set<String> initial;

  @override
  State<_FriendPicker> createState() => _FriendPickerState();
}

class _FriendPickerState extends State<_FriendPicker> {
  late final Set<String> _picked = {...widget.initial};
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    final query = _search.text.trim().toLowerCase();
    final friends = repo.myFriends
        .where((p) => p.name.toLowerCase().contains(query))
        .toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pick friends', style: AppText.topBar),
          const SizedBox(height: 4),
          Text('Only they (and you) will see this outing.',
              style: AppText.small),
          const SizedBox(height: 14),
          AppTextField(
            controller: _search,
            hint: 'Search your friends',
            prefix: const AppIcon(AppIcons.search),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: friends.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      repo.myFriends.isEmpty
                          ? 'Add friends first, from the Friends tab.'
                          : 'No friends match that name.',
                      style: AppText.small,
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: friends.length,
                    itemBuilder: (context, i) {
                      final p = friends[i];
                      final on = _picked.contains(p.id);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => setState(
                            () => on ? _picked.remove(p.id) : _picked.add(p.id)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Avatar(p.initials, size: 40),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(p.name, style: AppText.rowTitle),
                              ),
                              CheckBox(checked: on),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SizedBox(height: 16),
          AppButton.primary(
            _picked.isEmpty ? 'Done' : 'Share with ${_picked.length}',
            onPressed: () => Navigator.pop(context, _picked),
          ),
        ],
      ),
    );
  }
}

/// The 22 px check box from the post form ("Hard limit").
class CheckBox extends StatelessWidget {
  const CheckBox({super.key, required this.checked});
  final bool checked;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: checked ? AppColors.secondary : AppColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: appBorder,
      ),
      child: checked
          ? const AppIcon(AppIcons.check, color: AppColors.onSecondary)
          : null,
    );
  }
}
