import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/network/connectivity_network_status.dart';
import 'package:contacts_manager/data/remote/api_client.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/data/sync/sync_engine.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/domain/repositories/network_status.dart';
import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/delete_contact.dart';
import 'package:contacts_manager/domain/usecases/load_contacts_page.dart';
import 'package:contacts_manager/domain/usecases/retry_failed_sync.dart';
import 'package:contacts_manager/domain/usecases/search_remote_contacts.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:contacts_manager/domain/usecases/watch_contact.dart';
import 'package:contacts_manager/domain/usecases/watch_contacts.dart';
import 'package:contacts_manager/domain/usecases/watch_failed_sync_count.dart';
import 'package:contacts_manager/domain/usecases/watch_online.dart';
import 'package:dio/dio.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// The app's dependency graph. Tests override any of these with fakes.

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase(driftDatabase(name: 'contacts'));
  ref.onDispose(db.close);
  return db;
});

final dioProvider = Provider<Dio>((ref) {
  final dio = buildDio();
  ref.onDispose(dio.close);
  return dio;
});

final contactsRemoteDataSourceProvider = Provider<ContactsRemoteDataSource>(
  (ref) => ContactsRemoteDataSource(ref.watch(dioProvider)),
);

final contactsLocalDataSourceProvider = Provider<ContactsLocalDataSource>(
  (ref) => ContactsLocalDataSource(ref.watch(appDatabaseProvider)),
);

final networkStatusProvider = Provider<NetworkStatus>(
  (ref) => ConnectivityNetworkStatus(Connectivity()),
);

/// Started by the app's root widget, so it runs for the app's whole life.
final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    local: ref.watch(contactsLocalDataSourceProvider),
    remote: ref.watch(contactsRemoteDataSourceProvider),
    network: ref.watch(networkStatusProvider),
  )..start();
  // Android stops telling a backgrounded app about network changes, so
  // coming back to the app checks the queue as well.
  final lifecycle = AppLifecycleListener(
    onResume: () => unawaited(engine.sync()),
  );
  ref.onDispose(() {
    lifecycle.dispose();
    // Riverpod can't wait here, and the database closes next; the engine
    // writes nothing once disposed, so a push still out is harmless.
    unawaited(engine.dispose());
  });
  return engine;
});

final contactsRepositoryProvider = Provider<ContactsRepository>(
  (ref) => ContactsRepositoryImpl(
    ref.watch(contactsRemoteDataSourceProvider),
    ref.watch(contactsLocalDataSourceProvider),
  ),
);

final watchContactsProvider = Provider<WatchContacts>(
  (ref) => WatchContacts(ref.watch(contactsRepositoryProvider)),
);

final loadContactsPageProvider = Provider<LoadContactsPage>(
  (ref) => LoadContactsPage(ref.watch(contactsRepositoryProvider)),
);

final searchRemoteContactsProvider = Provider<SearchRemoteContacts>(
  (ref) => SearchRemoteContacts(ref.watch(contactsRepositoryProvider)),
);

final watchContactProvider = Provider<WatchContact>(
  (ref) => WatchContact(ref.watch(contactsRepositoryProvider)),
);

final createContactProvider = Provider<CreateContact>(
  (ref) => CreateContact(ref.watch(contactsRepositoryProvider)),
);

final updateContactProvider = Provider<UpdateContact>(
  (ref) => UpdateContact(ref.watch(contactsRepositoryProvider)),
);

final deleteContactProvider = Provider<DeleteContact>(
  (ref) => DeleteContact(ref.watch(contactsRepositoryProvider)),
);

final retryFailedSyncProvider = Provider<RetryFailedSync>(
  (ref) => RetryFailedSync(ref.watch(contactsRepositoryProvider)),
);

final watchFailedSyncCountProvider = Provider<WatchFailedSyncCount>(
  (ref) => WatchFailedSyncCount(ref.watch(contactsRepositoryProvider)),
);

final watchOnlineProvider = Provider<WatchOnline>(
  (ref) => WatchOnline(ref.watch(networkStatusProvider)),
);
