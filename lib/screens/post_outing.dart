import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/outing.dart';
import '../widgets/buttons.dart';
import '../widgets/outing_form.dart';
import '../widgets/page.dart';
import '../widgets/sheets.dart';

/// 03 Post outing  ·  /new
class PostOutingScreen extends StatefulWidget {
  const PostOutingScreen({super.key});

  @override
  State<PostOutingScreen> createState() => _PostOutingScreenState();
}

class _PostOutingScreenState extends State<PostOutingScreen> {
  OutingDraft? _draft;
  bool _posting = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draft != null) return;
    // "Who sees it" starts on what the host chose last time.
    final repo = RepoScope.read(context);
    final last = repo.lastVisibility;
    final myGroupIds = repo.myGroups.map((g) => g.id).toSet();
    _draft = OutingDraft()
      ..shareWithFriends = last.shareWithFriends
      ..specificFriendIds = last.specificFriendIds
          .where((id) => repo.areFriends(repo.meId, id))
          .toSet()
      ..groupIds = last.groupIds.intersection(myGroupIds);
    _draft!.isPublic = !_draft!.shareWithFriends &&
        _draft!.specificFriendIds.isEmpty &&
        _draft!.groupIds.isEmpty;
  }

  Future<void> _post(OutingDraft draft) async {
    final repo = RepoScope.read(context);
    final Outing created;
    setState(() => _posting = true);
    try {
      created = await repo.createOuting(draft);
    } on RuleError catch (e) {
      if (mounted) {
        setState(() => _posting = false);
        toast(context, e.message);
      }
      return;
    }
    if (!mounted) return;
    final shared = repo.recipientsOf(created).length;
    toast(
      context,
      switch (shared) {
        0 => 'Posted to Explore.',
        1 => 'Posted. Shared with 1 person.',
        _ => 'Posted. Shared with $shared people.',
      },
    );
    // The host lands on the new outing's page.
    context.pushReplacement('/outings/${created.id}');
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      gap: 20,
      children: [
        TopBar(
          title: 'New outing',
          action: TextAction('Cancel', onPressed: () => goBack(context)),
        ),
        OutingForm(
          initial: _draft!,
          submitLabel: _posting ? 'Posting…' : 'Post outing',
          busy: _posting,
          onSubmit: _post,
        ),
      ],
    );
  }
}
