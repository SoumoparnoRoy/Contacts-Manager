import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/presentation/common/match_range.dart';
import 'package:contacts_manager/presentation/router.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// One contact in the list or in search results. Cards in the same group read
/// as one stack: round outer corners, tight corners between cards.
class ContactCard extends StatelessWidget {
  const ContactCard({
    super.key,
    required this.contact,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    this.highlight = '',
  });

  static const minHeight = 72.0;

  final Contact contact;
  final bool isFirstInGroup;
  final bool isLastInGroup;

  /// Marked in the name if it's there, else in the email.
  final String highlight;

  static const _outer = Radius.circular(22);
  static const _inner = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = contact.fullName;
    final nameMatch = matchRange(name, highlight);
    final emailMatch = nameMatch == null
        ? emailMatchRange(contact.email, highlight)
        : null;
    return Padding(
      padding: EdgeInsets.only(bottom: isLastInGroup ? 0 : 3),
      child: Material(
        color: scheme.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: isFirstInGroup ? _outer : _inner,
            bottom: isLastInGroup ? _outer : _inner,
          ),
        ),
        child: InkWell(
          onTap: () => context.push(AppRoutes.detail(contact.id)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  ContactAvatar(contact: contact),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text.rich(
                          markMatch(
                            name.isEmpty ? 'No name' : name,
                            nameMatch,
                            scheme.primary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontStyle: name.isEmpty ? FontStyle.italic : null,
                          ),
                        ),
                        _EmailAndPhone(
                          contact: contact,
                          emailMatch: emailMatch,
                        ),
                      ],
                    ),
                  ),
                  if (contact.syncStatus != SyncStatus.synced) ...[
                    const SizedBox(width: 8),
                    SyncChip(status: contact.syncStatus),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "email · phone" on one line. The email gives way first, so the phone stays
/// readable; the phone only shortens when the text is scaled very large.
class _EmailAndPhone extends StatelessWidget {
  const _EmailAndPhone({required this.contact, this.emailMatch});

  final Contact contact;
  final (int, int)? emailMatch;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    TextStyle? styleFor(String value) =>
        value.isEmpty ? style?.copyWith(fontStyle: FontStyle.italic) : style;
    Text line(String text, String value, [(int, int)? match]) => Text.rich(
      markMatch(text, match, theme.colorScheme.primary),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: styleFor(value),
    );

    final email = line(
      contact.email.isEmpty ? 'No email' : contact.email,
      contact.email,
      emailMatch,
    );
    final phone = contact.phone.isEmpty ? 'No phone' : contact.phone;

    // With large text the two no longer fit side by side, so each gets a line.
    if (MediaQuery.textScalerOf(context).scale(14) > 18) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [email, line(phone, contact.phone)],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        children: [
          Flexible(child: email),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
            child: line(' · $phone', contact.phone),
          ),
        ],
      ),
    );
  }
}

class ContactAvatar extends StatelessWidget {
  const ContactAvatar({super.key, required this.contact, this.radius = 20});

  final Contact contact;
  final double radius;

  // Fixed colours, each dark enough for a white initial in both themes.
  static const _colors = [
    Color(0xFF1565C0),
    Color(0xFF00796B),
    Color(0xFF2E7D32),
    Color(0xFF6A1B9A),
    Color(0xFFAD1457),
    Color(0xFFBF360C),
    Color(0xFF3949AB),
    Color(0xFF6D4C41),
  ];

  @override
  Widget build(BuildContext context) {
    final name = contact.fullName;
    final image = contact.image;
    return CircleAvatar(
      radius: radius,
      // Keyed on the id so a contact keeps its colour when renamed; % on a
      // negative local id is still in range in Dart.
      backgroundColor: _colors[contact.id % _colors.length],
      foregroundImage: image.isEmpty ? null : NetworkImage(image),
      // Offline or a broken link: the initial underneath stays visible.
      onForegroundImageError: image.isEmpty ? null : (_, _) {},
      child: name.isEmpty
          ? Icon(Icons.person, color: Colors.white, size: radius * 1.2)
          : Text(
              String.fromCharCode(name.runes.first).toUpperCase(),
              // The initial keeps the same share of the circle at any size,
              // and doesn't grow with the text scale, or it would spill out.
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: Colors.white,
                fontSize: radius * 0.9,
                fontWeight: radius > 20 ? FontWeight.w400 : FontWeight.w500,
              ),
            ),
    );
  }
}

class SyncChip extends StatelessWidget {
  const SyncChip({super.key, required this.status});

  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final look = switch (status) {
      SyncStatus.synced => null,
      SyncStatus.pending => (
        Icons.schedule,
        'Pending',
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      SyncStatus.failed => (
        Icons.warning_amber_rounded,
        'Failed',
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    if (look == null) return const SizedBox.shrink();
    final (icon, label, background, foreground) = look;
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}

TextSpan markMatch(String text, (int, int)? match, Color color) {
  if (match == null) return TextSpan(text: text);
  final (start, end) = match;
  return TextSpan(
    children: [
      TextSpan(text: text.substring(0, start)),
      TextSpan(
        text: text.substring(start, end),
        style: TextStyle(fontWeight: FontWeight.w700, color: color),
      ),
      TextSpan(text: text.substring(end)),
    ],
  );
}
