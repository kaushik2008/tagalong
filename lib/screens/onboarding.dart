import 'package:material_ui/material_ui.dart';

import '../data/repo_scope.dart';
import '../theme.dart';
import '../widgets/buttons.dart';
import '../widgets/fields.dart';
import '../widgets/notify_preference.dart';
import '../widgets/page.dart';
import '../widgets/pick_chip.dart';
import '../widgets/sheets.dart';
import '../widgets/wide.dart';

const years = ['1st year', '2nd year', '3rd year', '4th year', 'Grad'];

/// Name, year and major. Shared by profile setup and Settings.
class ProfileFields extends StatelessWidget {
  const ProfileFields({
    super.key,
    required this.name,
    required this.major,
    required this.year,
    required this.onYearChanged,
  });

  final TextEditingController name;
  final TextEditingController major;
  final String year;
  final ValueChanged<String> onYearChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          label: 'Name',
          controller: name,
          hint: 'First and last name',
          textCapitalization: TextCapitalization.words,
        ),
        const SizedBox(height: 20),
        Labeled(
          'Year',
          gap: 8,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final y in years)
                PickChip(
                  label: y,
                  selected: year == y,
                  onTap: () => onYearChanged(y),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppTextField(
          label: 'Major (optional)',
          controller: major,
          hint: 'Data Science',
          textCapitalization: TextCapitalization.words,
        ),
      ],
    );
  }
}

/// Profile setup after the first sign-in  ·  /onboarding
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _name = TextEditingController();
  final _major = TextEditingController();
  String _year = '';
  bool _loaded = false;
  bool _saving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    _loaded = true;
    final me = RepoScope.read(context).me;
    _name.text = me.name;
    _major.text = me.major;
    _year = me.year;
  }

  @override
  void dispose() {
    _name.dispose();
    _major.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_year.isEmpty) {
      toast(context, 'Pick your year.');
      return;
    }
    final repo = RepoScope.read(context);
    setState(() => _saving = true);
    // The router moves on to the feed once onboarding is complete.
    await tryRule(
      context,
      () => repo.completeOnboarding(
        name: _name.text,
        year: _year,
        major: _major.text,
      ),
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      gap: 20,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flourish('Set up your profile', style: AppText.h1),
            const SizedBox(height: 4),
            Text('This is what other students see.', style: AppText.small),
          ],
        ),
        ProfileFields(
          name: _name,
          major: _major,
          year: _year,
          onYearChanged: (y) => setState(() => _year = y),
        ),
        const Aside(child: NotifyPreference()),
        Aside(
          child:
              AppButton.primary('Continue', onPressed: _saving ? null : _finish),
        ),
      ],
    );
  }
}
