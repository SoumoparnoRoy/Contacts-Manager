import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/sync_status.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/common/contact_provider.dart';
import 'package:contacts_manager/presentation/common/failure_message.dart';
import 'package:contacts_manager/presentation/common/retry_sync.dart';
import 'package:contacts_manager/presentation/contacts_list/contact_card.dart';
import 'package:contacts_manager/presentation/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ContactDetailScreen extends ConsumerWidget {
  const ContactDetailScreen({super.key, required this.id});

  final int id;

  static const _maxContentWidth = 760.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contact = ref.watch(contactProvider(id));
    final loaded = contact.value;
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (loaded != null) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit contact',
              onPressed: () => context.push(AppRoutes.edit(id)),
            ),
            PopupMenuButton<_MenuAction>(
              tooltip: 'More options',
              onSelected: (_) => _delete(context, ref, loaded),
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: _MenuAction.delete,
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline),
                      SizedBox(width: 12),
                      Text('Delete'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      body: switch (contact) {
        AsyncData(value: final c?) => _Details(contact: c),
        AsyncData() => const ContactGoneMessage(),
        AsyncError(:final error) => CenteredMessage(
          failureMessage(error is Failure ? error : UnknownFailure(error)),
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Contact contact,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => DeleteContactDialog(name: contact.fullName),
    );
    if (confirmed != true || !context.mounted) return;

    final delete = ref.read(deleteContactProvider);
    try {
      await delete(id);
    } catch (error) {
      if (!context.mounted) return;
      final failure = error is Failure ? error : UnknownFailure(error);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failureMessage(failure))));
      return;
    }
    if (!context.mounted) return;
    // Back to the list or search, which already show it gone. The router
    // always puts the list under a detail, so `go` is only a safety net.
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.contacts);
    }
  }
}

enum _MenuAction { delete }

/// Asks before deleting; returns true from the route only on Delete.
class DeleteContactDialog extends StatelessWidget {
  const DeleteContactDialog({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: const Text('Delete contact?'),
      content: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: name.isEmpty ? 'This contact' : name,
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: scheme.onSurface,
              ),
            ),
            const TextSpan(
              text:
                  " will be removed from your contacts. This can't be undone.",
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: scheme.error),
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
      ],
    );
  }
}

class _Details extends ConsumerWidget {
  const _Details({required this.contact});

  final Contact contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final name = contact.fullName;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: ContactDetailScreen._maxContentWidth,
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Center(child: ContactAvatar(contact: contact, radius: 56)),
            const SizedBox(height: 16),
            Text(
              name.isEmpty ? 'No name' : name,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontStyle: name.isEmpty ? FontStyle.italic : null,
              ),
            ),
            if (contact.syncStatus != SyncStatus.synced) ...[
              const SizedBox(height: 10),
              Center(child: SyncChip(status: contact.syncStatus)),
            ],
            const SizedBox(height: 28),
            const _SectionHeader('Contact info'),
            _InfoRow(
              icon: Icons.mail_outline,
              value: contact.email,
              missing: 'No email',
              label: 'Email',
              top: true,
            ),
            const SizedBox(height: 3),
            _InfoRow(
              icon: Icons.phone_outlined,
              value: contact.phone,
              missing: 'No phone',
              label: 'Phone',
              bottom: true,
            ),
            const SizedBox(height: 12),
            const _SectionHeader('Sync'),
            _SyncCard(
              status: contact.syncStatus,
              onRetry: () =>
                  retryFailedSync(context, ref, contactId: contact.id),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

/// A card in the list's style: round outer corners, tight ones where two
/// cards of the same group meet.
class _Card extends StatelessWidget {
  const _Card({
    required this.child,
    this.top = true,
    this.bottom = true,
    this.color,
  });

  final Widget child;
  final bool top;
  final bool bottom;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 72),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: color ?? Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(top ? 22 : 4),
        bottom: Radius.circular(bottom ? 22 : 4),
      ),
    ),
    child: child,
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.value,
    required this.missing,
    required this.label,
    this.top = false,
    this.bottom = false,
  });

  final IconData icon;
  final String value;
  final String missing;
  final String label;
  final bool top;
  final bool bottom;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final variant = theme.colorScheme.onSurfaceVariant;
    return _Card(
      top: top,
      bottom: bottom,
      child: Row(
        children: [
          Icon(icon, color: variant),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Long addresses wrap rather than hide part of themselves.
                SelectableText(
                  value.isEmpty ? missing : value,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontStyle: value.isEmpty ? FontStyle.italic : null,
                    color: value.isEmpty ? variant : null,
                  ),
                ),
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(color: variant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncCard extends StatelessWidget {
  const _SyncCard({required this.status, required this.onRetry});

  final SyncStatus status;

  /// Offered only once the change has stopped retrying by itself.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, title, body, background, foreground) = switch (status) {
      SyncStatus.synced => (
        Icons.cloud_done_outlined,
        'Synced',
        'Matches the server.',
        scheme.surfaceContainer,
        scheme.onSurface,
      ),
      SyncStatus.pending => (
        Icons.schedule,
        'Waiting to sync',
        'Saved on this device. It goes to the server when you are online.',
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      SyncStatus.failed => (
        Icons.warning_amber_rounded,
        "Couldn't sync",
        "The last change didn't reach the server.",
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return _Card(
      color: background,
      child: Row(
        children: [
          Icon(icon, color: foreground),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyLarge?.copyWith(color: foreground),
                ),
                Text(
                  body,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
          if (status == SyncStatus.failed)
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: foreground),
              child: const Text('Try Again'),
            ),
        ],
      ),
    );
  }
}

/// Shown when the contact was deleted, or the link named one that never
/// existed.
class ContactGoneMessage extends StatelessWidget {
  const ContactGoneMessage({super.key});

  @override
  Widget build(BuildContext context) =>
      const CenteredMessage('This contact no longer exists.');
}

class CenteredMessage extends StatelessWidget {
  const CenteredMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
