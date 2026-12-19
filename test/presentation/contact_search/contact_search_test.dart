import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/contact_search/contact_search.dart';
import 'package:contacts_manager/presentation/contact_search/contact_search_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/sync_fakes.dart';
import '../contacts_list/fakes.dart';
import 'fakes.dart';

// testWidgets runs on a fake clock, so tester.pump(duration) moves the
// debounce timer without real waiting. No widget is pumped.
void main() {
  late FakeSearchRemoteContacts searchRemote;
  late FakeNetworkStatus network;
  late ProviderContainer container;

  ContactSearchNotifier notifier() =>
      container.read(contactSearchProvider.notifier);
  ContactSearch state() => container.read(contactSearchProvider);

  void start() {
    searchRemote = FakeSearchRemoteContacts();
    network = FakeNetworkStatus();
    container = ProviderContainer(
      overrides: [
        searchRemoteContactsProvider.overrideWithValue(searchRemote),
        networkStatusProvider.overrideWithValue(network),
      ],
    );
    // Keeps the auto-disposed notifier alive between reads.
    container.listen(contactSearchProvider, (_, _) {});
  }

  const justBefore = Duration(milliseconds: 349);

  testWidgets('a burst of typing sends one request, for the last text', (
    tester,
  ) async {
    start();
    for (final text in ['e', 'em', 'emi', 'emil']) {
      notifier().setQuery(text);
      await tester.pump(const Duration(milliseconds: 120));
    }
    expect(searchRemote.calls, isEmpty);

    notifier().setQuery('emily');
    await tester.pump(justBefore);
    expect(searchRemote.calls, isEmpty);
    expect(state().query, '');

    await tester.pump(const Duration(milliseconds: 1));
    expect(searchRemote.calls, ['emily']);
    expect(state().query, 'emily');
    expect(state().isSearchingServer, isTrue);

    searchRemote.answers.single.complete();
    await tester.pump();
    expect(state().isSearchingServer, isFalse);
    container.dispose();
  });

  testWidgets('an answer for an older query is ignored', (tester) async {
    start();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);
    notifier().setQuery('emi');
    await tester.pump(ContactSearchNotifier.debounce);
    expect(searchRemote.calls, ['em', 'emi']);

    // "em" finishing late must not end the spinner that belongs to "emi".
    searchRemote.answers.first.complete();
    await tester.pump();
    expect(state().query, 'emi');
    expect(state().isSearchingServer, isTrue);

    searchRemote.answers.last.complete();
    await tester.pump();
    expect(state().isSearchingServer, isFalse);
    container.dispose();
  });

  testWidgets('a failure for an older query is ignored', (tester) async {
    start();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);
    notifier().setQuery('emi');
    await tester.pump(ContactSearchNotifier.debounce);

    searchRemote.answers.first.completeError(const NetworkFailure());
    await tester.pump();
    expect(state().serverFailure, isNull);
    expect(state().isSearchingServer, isTrue);
    container.dispose();
  });

  testWidgets('a cancelled request leaves no failure behind', (tester) async {
    start();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);

    searchRemote.answers.single.completeError(const CancelledFailure());
    await tester.pump();
    expect(state().serverFailure, isNull);
    expect(searchNote(state()), isNull);
    container.dispose();
  });

  testWidgets('offline keeps the query and notes it; retry asks again', (
    tester,
  ) async {
    start();
    searchRemote.failWith = const NetworkFailure();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);

    expect(state().query, 'em');
    expect(state().isSearchingServer, isFalse);
    expect(searchNote(state()), SearchNote.offline);

    searchRemote.failWith = null;
    notifier().retry();
    await tester.pump();
    expect(searchRemote.calls, ['em', 'em']);
    expect(state().serverFailure, isNull);
    expect(state().isSearchingServer, isTrue);
    container.dispose();
  });

  testWidgets('the network coming back searches again and clears the note', (
    tester,
  ) async {
    start();
    await tester.pump();
    searchRemote.failWith = const NetworkFailure();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);
    expect(searchNote(state()), SearchNote.offline);

    searchRemote.failWith = null;
    network.online = true;
    await tester.pump();

    expect(searchRemote.calls, ['em', 'em']);
    expect(searchNote(state()), isNull);
    expect(state().isSearchingServer, isTrue);
    container.dispose();
  });

  testWidgets('a server error is noted as one', (tester) async {
    start();
    searchRemote.failWith = const TimeoutFailure();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);

    expect(searchNote(state()), SearchNote.serverError);
    container.dispose();
  });

  testWidgets('an unexpected error stops the progress line', (tester) async {
    start();
    searchRemote.failWith = StateError('disk full');
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);

    expect(state().isSearchingServer, isFalse);
    expect(searchNote(state()), SearchNote.serverError);
    container.dispose();
  });

  testWidgets('the same query with a space added is not searched again', (
    tester,
  ) async {
    start();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);
    notifier().setQuery('em ');
    await tester.pump(ContactSearchNotifier.debounce);

    expect(searchRemote.calls, ['em']);
    container.dispose();
  });

  testWidgets('clearing applies at once and cancels the request', (
    tester,
  ) async {
    start();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);
    notifier().setQuery('');

    expect(state().query, '');
    expect(state().isSearchingServer, isFalse);
    expect(searchRemote.calls, ['em', '']);
    container.dispose();
  });

  testWidgets('leaving search cancels a request still in flight', (
    tester,
  ) async {
    start();
    notifier().setQuery('em');
    await tester.pump(ContactSearchNotifier.debounce);

    container.dispose();
    expect(searchRemote.calls, ['em', '']);
  });

  group('searchBody', () {
    const searching = ContactSearch(query: 'em', isSearchingServer: true);
    const done = ContactSearch(query: 'em');

    test('an empty query asks for one', () {
      expect(
        searchBody(const AsyncData([]), const ContactSearch()),
        isA<EmptyQueryBody>(),
      );
    });

    test('local matches show while the server is still asked', () {
      final body = searchBody(AsyncData([contact(1, 'Emily')]), searching);
      expect(body, isA<ResultsBody>());
    });

    test('"no matches" waits for the server', () {
      expect(searchBody(const AsyncData([]), searching), isA<WaitingBody>());
      expect(
        searchBody(const AsyncData([]), done),
        isA<NoResultsBody>().having((b) => b.query, 'query', 'em'),
      );
    });
  });
}
