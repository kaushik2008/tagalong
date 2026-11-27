import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../data/seed.dart';
import '../models/category.dart';
import '../theme.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import '../widgets/pick_chip.dart';
import '../widgets/sheets.dart';
import '../widgets/wide.dart';

/// 01 Sign in  ·  /login
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = RepoScope.of(context);
    // Checking for a saved session, or loading your data after Google.
    final busy = repo.restoring || repo.loading;
    final error = repo.signInError;

    final signIn = Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 76,
                  height: 76,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Text(
                    'TA',
                    style: AppText.display.copyWith(
                      fontSize: 30,
                      letterSpacing: -0.3,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // "Tag" in bold, "Along" in the italic flourish.
                Text.rich(
                  TextSpan(
                    style: AppText.display,
                    children: [
                      const TextSpan(text: 'Tag'),
                      TextSpan(
                        text: 'Along',
                        style: Flourish.italic(AppText.display),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Find people to tag along with: Target runs, dinners, '
                  'South Bay trips and more.',
                  textAlign: TextAlign.center,
                  style: AppText.small.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 64),
                if (busy)
                  const SizedBox(
                    height: 49, // the button's height, so nothing jumps
                    child: Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          color: AppColors.secondary,
                        ),
                      ),
                    ),
                  )
                else
                  AppButton.primary(
                    'Continue with Google',
                    onPressed: () => repo.isDemo
                        ? _showDemoSignIn(context)
                        : tryRule(context, repo.signInWithGoogle),
                  ),
                const SizedBox(height: 20),
                Text(
                  error ?? 'Only @berkeley.edu accounts can sign in.',
                  textAlign: TextAlign.center,
                  style: error == null
                      ? AppText.caption
                      : AppText.caption.copyWith(color: AppColors.error),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!Wide.of(context) || MediaQuery.sizeOf(context).width < 900) {
      return signIn;
    }

    // The website on a laptop: what TagAlong is on the left, sign-in on the
    // right. (Material gives the left half's text its style.)
    return Material(
      color: AppColors.background,
      child: Row(
        children: [
          const Expanded(child: _BrandPanel()),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: signIn,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The navy half of the wide sign-in page.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    final big = AppText.display.copyWith(
      fontSize: 64,
      height: 1.05,
      color: AppColors.onSecondary,
    );
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.secondary,
        border: Border(right: appBorderSide),
      ),
      padding: const EdgeInsets.all(56),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(AppText.caps('Berkeley students only'),
              style: AppText.label.copyWith(color: AppColors.primary)),
          const SizedBox(height: 14),
          // Two lines, always: in a narrower window the headline shrinks
          // to fit rather than breaking in the middle of a word.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              key: const ValueKey('sign-in-headline'),
              TextSpan(
                style: big,
                children: [
                  const TextSpan(text: 'Going somewhere?\nBring '),
                  TextSpan(
                    text: 'someone.',
                    style:
                        Flourish.italic(big).copyWith(color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Post what you\'re up to, see what others are doing, and tag '
            'along.',
            style: AppText.body.copyWith(
              fontSize: 18,
              color: AppColors.onSecondaryMuted,
            ),
          ),
          const SizedBox(height: 28),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final c in Category.values) CategoryTag(c)],
          ),
        ],
      ),
    );
  }
}

/// Demo mode only: stands in for the Google account picker. It applies the
/// same rule the server does: Berkeley emails only.
void _showDemoSignIn(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _DemoSignInSheet(),
  );
}

class _DemoSignInSheet extends StatefulWidget {
  const _DemoSignInSheet();

  @override
  State<_DemoSignInSheet> createState() => _DemoSignInSheetState();
}

class _DemoSignInSheetState extends State<_DemoSignInSheet> {
  final _email = TextEditingController(text: demoUserEmail);
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      RepoScope.read(context).signIn(_email.text);
    } on RuleError catch (e) {
      setState(() => _error = e.message);
      return;
    }
    // Signed in: close the sheet. The router then moves on to profile setup
    // or the feed.
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Sign in', style: AppText.topBar),
          const SizedBox(height: 6),
          Text(
            'This is the demo, with no server connected. Enter a Berkeley '
            'email to try the app. $demoUserEmail has friends, groups and '
            'outings already set up.',
            style: AppText.small,
          ),
          const SizedBox(height: 14),
          AppTextField(
            label: 'Berkeley email',
            controller: _email,
            hint: 'you@berkeley.edu',
            keyboardType: TextInputType.emailAddress,
            textCapitalization: TextCapitalization.none,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 6),
            Text(
              _error!,
              style: AppText.caption.copyWith(color: AppColors.error),
            ),
          ],
          const SizedBox(height: 16),
          AppButton.primary('Sign in', onPressed: _submit),
        ],
      ),
    );
  }
}
