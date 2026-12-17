import 'package:contacts_manager/data/local/app_database.dart';
import 'package:contacts_manager/data/local/contacts_local_data_source.dart';
import 'package:contacts_manager/data/remote/api_client.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/data/repositories/contacts_repository_impl.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/delete_contact.dart';
import 'package:contacts_manager/domain/usecases/load_contacts_page.dart';
import 'package:contacts_manager/domain/usecases/search_remote_contacts.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:contacts_manager/domain/usecases/watch_contact.dart';
import 'package:contacts_manager/domain/usecases/watch_contacts.dart';
import 'package:dio/dio.dart';
import 'package:drift_flutter/drift_flutter.dart';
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
