import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_list_view.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_paging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/sync_fakes.dart';
import 'fakes.dart';

void main() {
  group('ContactsPagingNotifier', () {
    late FakeLoadContactsPage loadPage;
    late ProviderContainer container;
    late FakeNetworkStatus network;

    ContactsPagingNotifier notifier() =>
        container.read(contactsPagingProvider.notifier);
    ContactsPaging state() => container.read(contactsPagingProvider);

    Future<void> startAndLoadFirstPage() async {
      container.read(contactsPagingProvider);
      // The first page starts in a microtask after build.
      await Future<void>.delayed(Duration.zero);
    }

    setUp(() {
      loadPage = FakeLoadContactsPage((_) async => true);
      network = FakeNetworkStatus(online: true);
      container = ProviderContainer(
        overrides: [
          loadContactsPageProvider.overrideWithValue(loadPage),
          networkStatusProvider.overrideWithValue(network),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('counts skip in server pages fetched', () async {
      await startAndLoadFirstPage();
      await notifier().loadMore();

      expect(loadPage.calls, [0, 20]);
      expect(state().nextSkip, 40);
    });

    test('refresh reloads page one and keeps the paging position', () async {
      await startAndLoadFirstPage();
      await notifier().loadMore();

      expect(await notifier().refresh(), isNull);

      expect(loadPage.calls, [0, 20, 0]);
      expect(state().nextSkip, 40);
    });

    test('a failed page keeps its place, so Retry asks for it again', () async {
      await startAndLoadFirstPage();
      loadPage.onLoad = (_) async => throw const NetworkFailure();
      await notifier().loadMore();

      expect(state().failure, isA<NetworkFailure>());
      expect(state().nextSkip, 20);

      loadPage.onLoad = (_) async => true;
      await notifier().loadMore();

      expect(loadPage.calls, [0, 20, 20]);
      expect(state().failure, isNull);
    });

    test(
      'a page that failed offline loads again when the network returns',
      () async {
        // The list screen watches it; unwatched, Riverpod pauses its listeners.
        container.listen(contactsPagingProvider, (_, _) {});
        network.online = false;
        loadPage.onLoad = (_) async => throw const NetworkFailure();
        await startAndLoadFirstPage();
        expect(state().failure, isA<NetworkFailure>());

        loadPage.onLoad = (_) async => true;
        network.online = true;
        await pumpEventQueue();

        expect(loadPage.calls, [0, 0]);
        expect(state().failure, isNull);
        expect(state().nextSkip, 20);
      },
    );

    test('a server error waits for Retry when the network returns', () async {
      container.listen(contactsPagingProvider, (_, _) {});
      network.online = false;
      loadPage.onLoad = (_) async => throw const ServerFailure(500);
      await startAndLoadFirstPage();

      network.online = true;
      await pumpEventQueue();

      expect(loadPage.calls, [0]);
      expect(state().failure, isA<ServerFailure>());
    });

    test(
      'a failed refresh at the end of the list leaves no dead Retry',
      () async {
        loadPage.onLoad = (_) async => false;
        await startAndLoadFirstPage();

        loadPage.onLoad = (_) async => throw const NetworkFailure();
        expect(await notifier().refresh(), isA<NetworkFailure>());

        expect(state().failure, isNull);
        expect(state().nextSkip, 20);
      },
    );

    test('stops asking once the server has no more pages', () async {
      loadPage.onLoad = (_) async => false;
      await startAndLoadFirstPage();
      await notifier().loadMore();

      expect(loadPage.calls, [0]);
      expect(state().hasMore, isFalse);
    });
  });

  group('groupByLetter', () {
    test('adds a header per letter and marks each group\'s ends', () {
      final items = groupByLetter([
        contact(1, 'Aaron'),
        contact(2, 'abigail'),
        contact(3, 'Brooklyn'),
        contact(4, 'Øyvind'),
        contact(5, '1st floor'),
      ]);

      String describe(ContactsListItem item) => switch (item) {
        LetterHeader(:final letter) => '[$letter]',
        ContactEntry(
          :final contact,
          :final isFirstInGroup,
          :final isLastInGroup,
        ) =>
          '${contact.id}${isFirstInGroup ? '^' : ''}${isLastInGroup ? 'v' : ''}',
      };

      expect(items.map(describe), [
        '[A]', '1^', '2v', //
        '[B]', '3^v', //
        '[#]', '4^', '5v',
      ]);
    });
  });
}
