import 'dart:async';

import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/domain/usecases/search_remote_contacts.dart';
import 'package:contacts_manager/presentation/common/online_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'contact_search.freezed.dart';

final contactSearchProvider =
    NotifierProvider.autoDispose<ContactSearchNotifier, ContactSearch>(
      ContactSearchNotifier.new,
    );

/// The matches for the current query, always read from the local database.
/// Server results reach this list only by being stored first.
final contactSearchResultsProvider = StreamProvider.autoDispose<List<Contact>>((
  ref,
) {
  final query = ref.watch(contactSearchProvider.select((s) => s.query));
  if (query.isEmpty) return Stream.value(const []);
  return ref.watch(watchContactsProvider)(query: query);
});

@freezed
abstract class ContactSearch with _$ContactSearch {
  /// [query] is the debounced, trimmed text the results are for, not what is
  /// in the field right now. [serverFailure] is only ever the current query's.
  const factory ContactSearch({
    @Default('') String query,
    @Default(false) bool isSearchingServer,
    Failure? serverFailure,
  }) = _ContactSearch;
}

class ContactSearchNotifier extends Notifier<ContactSearch> {
  static const debounce = Duration(milliseconds: 350);

  Timer? _timer;
  late SearchRemoteContacts _searchRemote;

  // Bumped by every applied query. A server answer that comes back with an
  // older number belongs to text the user has since changed, so it is dropped.
  int _generation = 0;

  @override
  ContactSearch build() {
    _searchRemote = ref.read(searchRemoteContactsProvider);
    ref.onDispose(() {
      _timer?.cancel();
      _generation++;
      // Leaving search cancels a request still in flight.
      unawaited(_searchRemote(''));
    });
    // A search that failed for want of a connection runs again once there is
    // one, which also clears its offline note.
    ref.listen(onlineProvider, (previous, next) {
      final failure = state.serverFailure;
      if (next.value == true &&
          previous?.value != true &&
          (failure is NetworkFailure || failure is TimeoutFailure)) {
        retry();
      }
    });
    return const ContactSearch();
  }

  void setQuery(String text) {
    _timer?.cancel();
    final query = text.trim();
    // Typing a space, or typing and deleting a letter, lands on the query
    // already shown: nothing to search again.
    if (query == state.query) return;
    if (query.isEmpty) {
      unawaited(_apply(''));
      return;
    }
    _timer = Timer(debounce, () => unawaited(_apply(query)));
  }

  void retry() {
    if (state.query.isNotEmpty) unawaited(_apply(state.query));
  }

  Future<void> _apply(String query) async {
    final generation = ++_generation;
    state = ContactSearch(query: query, isSearchingServer: query.isNotEmpty);
    try {
      await _searchRemote(query);
      if (_isCurrent(generation)) {
        state = state.copyWith(isSearchingServer: false);
      }
    } on CancelledFailure {
      // A newer query replaced this one, and its own call owns the state.
    } on Failure catch (failure) {
      _fail(generation, failure);
    } catch (error) {
      // Storing the matches can fail too (a full disk); without this the
      // progress line would run until the query changed.
      _fail(generation, UnknownFailure(error));
    }
  }

  void _fail(int generation, Failure failure) {
    if (_isCurrent(generation)) {
      state = state.copyWith(isSearchingServer: false, serverFailure: failure);
    }
  }

  bool _isCurrent(int generation) => ref.mounted && generation == _generation;
}
