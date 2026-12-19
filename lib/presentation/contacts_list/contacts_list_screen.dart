import 'package:contacts_manager/presentation/common/failure_message.dart';
import 'package:contacts_manager/presentation/contacts_list/contact_card.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_list_view.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_paging.dart';
import 'package:contacts_manager/presentation/contacts_list/failed_sync_banner.dart';
import 'package:contacts_manager/presentation/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

class ContactsListScreen extends ConsumerWidget {
  const ContactsListScreen({super.key});

  // A phone-width column reads better than rows stretched across a tablet.
  static const _maxContentWidth = 760.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = contactsListView(
      ref.watch(contactsProvider),
      ref.watch(contactsPagingProvider),
    );
    final paging = ref.read(contactsPagingProvider.notifier);

    Future<void> refresh() async {
      final failure = await paging.refresh();
      if (failure == null || !context.mounted || view is! LoadedView) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failureMessage(failure))));
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: _SearchField(),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 4),
                  child: _CreatePill(),
                ),
                const FailedSyncBanner(),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: refresh,
                    child: CustomScrollView(
                      // Pull-to-refresh also works on the empty, offline and
                      // error states, which don't fill the screen.
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        switch (view) {
                          InitialLoadingView() => const _PlaceholderCards(),
                          OfflineView() => _MessageSliver.offline(
                            onRetry: paging.loadMore,
                          ),
                          ErrorView(:final failure) => _MessageSliver.error(
                            failure: failureMessage(failure),
                            onRetry: paging.loadMore,
                          ),
                          EmptyView() => const _MessageSliver.empty(),
                          LoadedView(:final items, :final footer) =>
                            _ContactsSliver(
                              items: items,
                              footer: footer,
                              onLoadMore: paging.loadMore,
                            ),
                        },
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Looks like a search field but is a button: tapping it opens search, where
/// the real field takes the keyboard.
class _SearchField extends StatelessWidget {
  const _SearchField();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(AppRoutes.search),
        child: Semantics(
          button: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.search, color: color),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      'Search contacts',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(color: color),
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
}

class _CreatePill extends StatelessWidget {
  const _CreatePill();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSecondaryContainer;
    return Material(
      color: theme.colorScheme.secondaryContainer,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push(AppRoutes.create),
        child: Semantics(
          button: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.person_add_alt_1_outlined, color: color),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      'Create new contact',
                      style: theme.textTheme.labelLarge?.copyWith(color: color),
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
}

class _ContactsSliver extends StatelessWidget {
  const _ContactsSliver({
    required this.items,
    required this.footer,
    required this.onLoadMore,
  });

  final List<ContactsListItem> items;
  final ListFooter footer;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    final hasFooter = footer is! NoFooter;
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      sliver: SliverList.builder(
        itemCount: items.length + (hasFooter ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == items.length) {
            return _Footer(footer: footer, onLoadMore: onLoadMore);
          }
          return switch (items[index]) {
            LetterHeader(:final letter) => _LetterHeader(
              letter,
              key: ValueKey('header-$letter'),
            ),
            ContactEntry(
              :final contact,
              :final isFirstInGroup,
              :final isLastInGroup,
            ) =>
              ContactCard(
                key: ValueKey(contact.id),
                contact: contact,
                isFirstInGroup: isFirstInGroup,
                isLastInGroup: isLastInGroup,
              ),
          };
        },
      ),
    );
  }
}

class _LetterHeader extends StatelessWidget {
  const _LetterHeader(this.letter, {super.key});

  final String letter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
        child: Text(
          letter,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

/// The last list item. Building it means the user has scrolled to the end, so
/// it asks for the next page; a failed page waits for Retry instead.
class _Footer extends StatelessWidget {
  const _Footer({required this.footer, required this.onLoadMore});

  final ListFooter footer;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) {
    switch (footer) {
      case FailedFooter(:final failure):
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                failureMessage(failure),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              TextButton(onPressed: onLoadMore, child: const Text('Retry')),
            ],
          ),
        );
      case LoadingFooter():
        // The notifier ignores the call while a page is already loading.
        WidgetsBinding.instance.addPostFrameCallback((_) => onLoadMore());
        return const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Center(
            child: CircularProgressIndicator(
              semanticsLabel: 'Loading more contacts',
            ),
          ),
        );
      case NoFooter():
        return const SizedBox.shrink();
    }
  }
}

class _PlaceholderCards extends StatelessWidget {
  const _PlaceholderCards();

  static const _count = 8;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget bar(double widthFactor, double height) => FractionallySizedBox(
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(height / 2),
        ),
      ),
    );

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 44, 16, 16),
      sliver: SliverToBoxAdapter(
        child: Semantics(
          label: 'Loading contacts',
          child: ExcludeSemantics(
            child: Column(
              children: [
                for (var i = 0; i < _count; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Container(
                      height: 72,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.vertical(
                          top: Radius.circular(i == 0 ? 22 : 4),
                          bottom: Radius.circular(i == _count - 1 ? 22 : 4),
                        ),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                bar(i.isEven ? 0.45 : 0.35, 14),
                                const SizedBox(height: 8),
                                bar(i.isEven ? 0.75 : 0.65, 12),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The offline, error and empty states: an icon, a title, a line of text and,
/// where there is something to try again, a Retry button.
class _MessageSliver extends StatelessWidget {
  const _MessageSliver.offline({required this.onRetry})
    : kind = _MessageKind.offline,
      body =
          'Connect to the internet to load your contacts. Anything you add now '
          'is saved on this device and syncs later.';

  const _MessageSliver.error({required String failure, required this.onRetry})
    : kind = _MessageKind.error,
      body = failure;

  const _MessageSliver.empty()
    : kind = _MessageKind.empty,
      body = 'Contacts you create show up here.',
      onRetry = null;

  final _MessageKind kind;
  final String body;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, title, background, foreground) = switch (kind) {
      _MessageKind.offline => (
        Icons.cloud_off_outlined,
        "You're offline",
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      _MessageKind.error => (
        Icons.error_outline,
        "Couldn't load contacts",
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
      _MessageKind.empty => (
        Icons.person_outline,
        'No contacts yet',
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
    };

    return SliverFillRemaining(
      hasScrollBody: false,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(32, 24, 32, 48),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 44,
                  backgroundColor: background,
                  child: Icon(icon, size: 40, color: foreground),
                ),
                const SizedBox(height: 20),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                if (onRetry case final retry?) ...[
                  const SizedBox(height: 24),
                  FilledButton(onPressed: retry, child: const Text('Retry')),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _MessageKind { offline, error, empty }
