import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_paging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the list screen shows, worked out from the stored rows and the paging
/// state. Kept apart from the widgets so each state is easy to reason about.
sealed class ContactsListView {
  const ContactsListView();
}

final class InitialLoadingView extends ContactsListView {
  const InitialLoadingView();
}

/// Nothing stored yet and no connection: the first launch offline.
final class OfflineView extends ContactsListView {
  const OfflineView();
}

final class ErrorView extends ContactsListView {
  const ErrorView(this.failure);

  final Failure failure;
}

final class EmptyView extends ContactsListView {
  const EmptyView();
}

final class LoadedView extends ContactsListView {
  const LoadedView(this.items, this.footer);

  final List<ContactsListItem> items;
  final ListFooter footer;
}

sealed class ListFooter {
  const ListFooter();
}

final class NoFooter extends ListFooter {
  const NoFooter();
}

final class LoadingFooter extends ListFooter {
  const LoadingFooter();
}

final class FailedFooter extends ListFooter {
  const FailedFooter(this.failure);

  final Failure failure;
}

sealed class ContactsListItem {
  const ContactsListItem();
}

final class LetterHeader extends ContactsListItem {
  const LetterHeader(this.letter);

  final String letter;
}

final class ContactEntry extends ContactsListItem {
  const ContactEntry(
    this.contact, {
    required this.isFirstInGroup,
    required this.isLastInGroup,
  });

  final Contact contact;
  final bool isFirstInGroup;
  final bool isLastInGroup;
}

ContactsListView contactsListView(
  AsyncValue<List<Contact>> rows,
  ContactsPaging paging,
) {
  final contacts = rows.value;
  if (contacts == null) {
    return rows.hasError
        ? ErrorView(UnknownFailure(rows.error!))
        : const InitialLoadingView();
  }

  if (contacts.isEmpty) {
    if (paging.failure case final failure?) {
      return failure is NetworkFailure
          ? const OfflineView()
          : ErrorView(failure);
    }
    if (paging.isLoading || !paging.hasLoadedAPage) {
      return const InitialLoadingView();
    }
    if (!paging.hasMore) return const EmptyView();
    // Every stored row is deleted here but the server has more pages: show
    // the footer so the next page loads.
  }

  final ListFooter footer = switch (paging) {
    ContactsPaging(failure: final failure?) => FailedFooter(failure),
    ContactsPaging(isLoading: true) ||
    ContactsPaging(hasMore: true) => const LoadingFooter(),
    _ => const NoFooter(),
  };
  return LoadedView(groupByLetter(contacts), footer);
}

/// The letter a contact is filed under. Must match the database's ordering
/// in `ContactsLocalDataSource.watchContacts`: an ASCII letter, else "#".
String sectionLetter(Contact contact) {
  final name = contact.firstName;
  if (name.isEmpty) return '#';
  final first = name[0];
  return _asciiLetter.hasMatch(first) ? first.toUpperCase() : '#';
}

final _asciiLetter = RegExp('[A-Za-z]');

/// Interleaves letter headers with the contacts, which arrive sorted.
List<ContactsListItem> groupByLetter(List<Contact> contacts) {
  final items = <ContactsListItem>[];
  for (var i = 0; i < contacts.length; i++) {
    final letter = sectionLetter(contacts[i]);
    final startsGroup = i == 0 || sectionLetter(contacts[i - 1]) != letter;
    final endsGroup =
        i == contacts.length - 1 || sectionLetter(contacts[i + 1]) != letter;
    if (startsGroup) items.add(LetterHeader(letter));
    items.add(
      ContactEntry(
        contacts[i],
        isFirstInGroup: startsGroup,
        isLastInGroup: endsGroup,
      ),
    );
  }
  return items;
}
