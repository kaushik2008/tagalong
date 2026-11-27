import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/person.dart';
import '../models/social.dart';
import '../services/links.dart';
import '../theme.dart';
import 'app_icon.dart';
import 'fields.dart';
import 'sheets.dart';
import 'stamp.dart';
import 'wide.dart';

AppIconData socialIcon(SocialNetwork network) => switch (network) {
      SocialNetwork.instagram => AppIcons.instagram,
      SocialNetwork.linkedin => AppIcons.linkedin,
      SocialNetwork.tiktok => AppIcons.tiktok,
      SocialNetwork.x => AppIcons.xTwitter,
      SocialNetwork.threads => AppIcons.threads,
      SocialNetwork.facebook => AppIcons.facebook,
      SocialNetwork.other => AppIcons.link,
    };

/// The handles a student chose to show, as small buttons on their profile.
/// Tapping one opens that page. Takes no space when they added none.
class SocialLinks extends StatelessWidget {
  const SocialLinks(this.person, {super.key});

  final Person person;

  Future<void> _open(
      BuildContext context, SocialNetwork network, String value) async {
    final link = network.linkFor(value);
    if (link == null) {
      // An "Other" that isn't a web address (a Discord name, say).
      await Clipboard.setData(ClipboardData(text: value));
      if (context.mounted) toast(context, 'Copied.');
      return;
    }
    final ok = await Links.open(link);
    if (!ok && context.mounted) {
      toast(context, 'Couldn\'t open ${network.label}.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final socials = person.socials;
    if (socials.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final network in SocialNetwork.values)
          if (socials[network] case final String value)
            Stamp(
              key: ValueKey('social-${network.name}'),
              onTap: () => _open(context, network, value),
              semanticLabel: '${network.label}: ${network.display(value)}',
              radius: 10,
              depth: 2,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(socialIcon(network)),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      network.display(value),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.meta.copyWith(color: AppColors.onSurface),
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

/// One optional field per network, for Settings. Whatever is left blank
/// stays off the profile.
class SocialFields extends StatelessWidget {
  const SocialFields(this.controllers, {super.key});

  final Map<SocialNetwork, TextEditingController> controllers;

  static String _hint(SocialNetwork network) => switch (network) {
        SocialNetwork.linkedin => 'The end of your profile link',
        SocialNetwork.other => 'A website, Discord name, anything else',
        _ => 'Username',
      };

  @override
  Widget build(BuildContext context) {
    final fields = [
      for (final network in SocialNetwork.values)
        AppTextField(
          key: ValueKey('social-field-${network.name}'),
          label: network.label,
          controller: controllers[network]!,
          hint: _hint(network),
          maxLength: 100,
          autocorrect: false,
          keyboardType: network == SocialNetwork.other
              ? TextInputType.text
              : TextInputType.url,
          textCapitalization: TextCapitalization.none,
          prefix:
              AppIcon(socialIcon(network), color: AppColors.onSurfaceVariant),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Social handles', style: AppText.section),
        const SizedBox(height: 4),
        Text(
          'Optional. Add the ones you want on your profile and leave the '
          'rest blank.',
          style: AppText.small,
        ),
        const SizedBox(height: 14),
        // One under another on a phone; two across when the website is wide.
        Tiles(fields, minWidth: 240, maxColumns: 2, gap: 14),
      ],
    );
  }
}
