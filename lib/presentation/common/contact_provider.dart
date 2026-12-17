import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One contact as the database has it now; null once it is gone.
final contactProvider = StreamProvider.autoDispose.family<Contact?, int>(
  (ref, id) => ref.watch(watchContactProvider)(id),
);
