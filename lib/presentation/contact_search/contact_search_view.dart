import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/contact_search/contact_search.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the search screen's body shows.
sealed class SearchBody {
  const SearchBody();
}

final class EmptyQueryBody extends SearchBody {
  const EmptyQueryBody();
}

/// No local matches yet, but the server may still bring some: show nothing
/// under the progress line rather than a "no matches" that might flip.
final class WaitingBody extends SearchBody {
  const WaitingBody();
}

final class ResultsBody extends SearchBody {
  const ResultsBody(this.contacts);

  final List<Contact> contacts;
}

final class NoResultsBody extends SearchBody {
  const NoResultsBody(this.query);

  final String query;
}

final class SearchErrorBody extends SearchBody {
  const SearchErrorBody(this.failure);

  final Failure failure;
}

enum SearchNote { offline, serverError }

SearchBody searchBody(AsyncValue<List<Contact>> rows, ContactSearch search) {
  if (search.query.isEmpty) return const EmptyQueryBody();
  final contacts = rows.value;
  if (contacts == null) {
    return rows.hasError
        ? SearchErrorBody(UnknownFailure(rows.error!))
        : const WaitingBody();
  }
  if (contacts.isNotEmpty) return ResultsBody(contacts);
  return search.isSearchingServer
      ? const WaitingBody()
      : NoResultsBody(search.query);
}

SearchNote? searchNote(ContactSearch search) => switch (search.serverFailure) {
  null || CancelledFailure() => null,
  NetworkFailure() => SearchNote.offline,
  _ => SearchNote.serverError,
};
