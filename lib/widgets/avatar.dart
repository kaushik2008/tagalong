import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../data/repo_scope.dart';
import '../models/person.dart';
import '../theme.dart';

/// Figma Avatar: a photo, or initials on a pale tile, with a navy outline.
///
/// Avatars are rounded squares. The only round one is the big avatar at the
/// top of a profile, which passes [radius] as half its size.
class Avatar extends StatelessWidget {
  const Avatar(this.initials,
      {super.key, this.size = 32, this.radius, this.photo});

  final String initials;
  final double size;

  /// Corner rounding. By default 8 for small avatars and 12 for larger ones.
  final double? radius;

  /// Shown instead of the initials. While it loads, or if it can't be
  /// fetched, the initials are shown.
  final ImageProvider? photo;

  @override
  Widget build(BuildContext context) {
    final corners =
        BorderRadius.circular(radius ?? (size >= 48 ? 12 : 8));
    final letters = Center(
      child: Text(
        initials,
        style: AppText.smallStrong.copyWith(
          fontSize: size >= 80 ? 28 : 12,
          fontWeight: FontWeight.w700,
          color: AppColors.secondary,
        ),
      ),
    );
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration:
          BoxDecoration(color: AppColors.avatarFill, borderRadius: corners),
      // The outline is drawn over the photo, so it stays crisp.
      foregroundDecoration:
          BoxDecoration(borderRadius: corners, border: appBorder),
      child: photo == null
          ? letters
          : Image(
              image: photo!,
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              // The person's name is already beside every avatar.
              excludeFromSemantics: true,
              frameBuilder: (_, child, frame, _) =>
                  frame == null ? letters : child,
              errorBuilder: (_, _, _) => letters,
            ),
    );
  }
}

/// A person's photo, or null when they have none.
ImageProvider? personPhoto(Repo repo, Person person) {
  // Demo mode keeps the picked picture itself.
  final bytes = person.photoBytes;
  if (bytes != null) return MemoryImage(bytes);
  final url = repo.photoUrl(person);
  return url == null ? null : NetworkImage(url);
}

/// [Avatar] for a student: their photo when they added one.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar(this.person, {super.key, this.size = 32, this.radius});

  final Person person;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    return Avatar(
      person.initials,
      size: size,
      radius: radius,
      photo: personPhoto(RepoScope.of(context), person),
    );
  }
}

/// Overlapping row of avatars (outing cards, who's going, group members).
class AvatarStack extends StatelessWidget {
  const AvatarStack(this.people, {super.key, this.size = 32, this.overlap = 8});

  final List<Person> people;
  final double size;
  final double overlap;

  @override
  Widget build(BuildContext context) {
    if (people.isEmpty) return const SizedBox.shrink();
    final step = size - overlap;
    return SizedBox(
      width: size + step * (people.length - 1),
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < people.length; i++)
            Positioned(
              left: step * i,
              child: PersonAvatar(people[i], size: size),
            ),
        ],
      ),
    );
  }
}
