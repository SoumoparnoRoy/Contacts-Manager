import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/presentation/common/failure_message.dart';
import 'package:contacts_manager/presentation/contact_search/contact_search.dart';
import 'package:contacts_manager/presentation/contact_search/contact_search_view.dart';
import 'package:contacts_manager/presentation/contacts_list/contact_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ContactSearchScreen extends ConsumerStatefulWidget {
  const ContactSearchScreen({super.key});

  // Same column as the list, so the bar doesn't jump when search opens.
  static const _maxContentWidth = 760.0;

  @override
  ConsumerState<ContactSearchScreen> createState() =>
      _ContactSearchScreenState();
}

class _ContactSearchScreenState extends ConsumerState<ContactSearchScreen> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final search = ref.watch(contactSearchProvider);
    final body = searchBody(ref.watch(contactSearchResultsProvider), search);
    final note = searchNote(search);
    final notifier = ref.read(contactSearchProvider.notifier);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: ContactSearchScreen._maxContentWidth,
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: _SearchBar(
                    controller: _controller,
                    onChanged: notifier.setQuery,
                  ),
                ),
                _ProgressLine(visible: search.isSearchingServer),
                if (note != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: _NoteBanner(note: note, onRetry: notifier.retry),
                  ),
                Expanded(
                  child: switch (body) {
                    EmptyQueryBody() => const _Message(
                      icon: Icons.search,
                      title: 'Search your contacts',
                      body:
                          'Type a name or email. Contacts saved on this '
                          'device show up even when you are offline.',
                    ),
                    WaitingBody() => const SizedBox.shrink(),
                    ResultsBody(:final contacts) => _Results(
                      contacts: contacts,
                      query: search.query,
                    ),
                    NoResultsBody(:final query) => _Message(
                      icon: Icons.search_off,
                      title: 'No matches for “$query”',
                      body:
                          'Check the spelling, or try part of a name or email.',
                    ),
                    SearchErrorBody(:final failure) => _Message(
                      icon: Icons.error_outline,
                      title: "Couldn't search contacts",
                      body: failureMessage(failure),
                    ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      shape: const StadiumBorder(),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back),
                tooltip: 'Back',
                onPressed: () => Navigator.maybePop(context),
              ),
              Expanded(
                // The hint disappears once there is text, and with it the
                // field's name for screen readers.
                child: Semantics(
                  label: 'Search contacts',
                  child: TextField(
                    controller: controller,
                    autofocus: true,
                    textInputAction: TextInputAction.search,
                    style: theme.textTheme.bodyLarge,
                    decoration: const InputDecoration(
                      hintText: 'Search contacts',
                      border: InputBorder.none,
                    ),
                    onChanged: onChanged,
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: controller,
                builder: (context, _) => controller.text.isEmpty
                    ? const SizedBox(width: 48)
                    : IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Clear search',
                        onPressed: () {
                          controller.clear();
                          onChanged('');
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shown while the server is asked; the space is kept when it's hidden so the
/// results don't shift.
class _ProgressLine extends StatelessWidget {
  const _ProgressLine({required this.visible});

  final bool visible;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(40, 6, 40, 0),
    child: SizedBox(
      height: 4,
      child: visible
          ? LinearProgressIndicator(
              borderRadius: BorderRadius.circular(2),
              semanticsLabel: 'Searching the server',
            )
          : null,
    ),
  );
}

class _NoteBanner extends StatelessWidget {
  const _NoteBanner({required this.note, required this.onRetry});

  final SearchNote note;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (icon, text, background, foreground) = switch (note) {
      SearchNote.offline => (
        Icons.cloud_off_outlined,
        "You're offline. Showing matches saved on this device.",
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
      SearchNote.serverError => (
        Icons.error_outline,
        "Couldn't reach the server. Showing matches saved on this device.",
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return Semantics(
      liveRegion: true,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                Icon(icon, size: 20, color: foreground),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: foreground,
                    ),
                  ),
                ),
                // Offline, Retry would only fail again; the search runs again
                // with the next change to the query.
                if (note == SearchNote.serverError)
                  TextButton(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(foregroundColor: foreground),
                    child: const Text('Retry'),
                  )
                else
                  const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({required this.contacts, required this.query});

  final List<Contact> contacts;
  final String query;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = contacts.length;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: count + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Semantics(
            header: true,
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
              child: Text(
                count == 1 ? '1 contact' : '$count contacts',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          );
        }
        final i = index - 1;
        return ContactCard(
          key: ValueKey(contacts[i].id),
          contact: contacts[i],
          isFirstInGroup: i == 0,
          isLastInGroup: i == count - 1,
          highlight: query,
        );
      },
    );
  }
}

/// The empty-query, no-results and error messages. Scrolls when large text or
/// a landscape phone leaves too little height.
class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        // Fills the viewport without SliverFillRemaining; see _MessageSliver
        // in the list screen for why.
        SliverLayoutBuilder(
          builder: (context, constraints) => SliverToBoxAdapter(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.viewportMainAxisExtent,
              ),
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
                          backgroundColor: scheme.secondaryContainer,
                          child: Icon(
                            icon,
                            size: 40,
                            color: scheme.onSecondaryContainer,
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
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
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
