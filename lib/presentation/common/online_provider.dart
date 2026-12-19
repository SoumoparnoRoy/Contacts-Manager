import 'package:contacts_manager/data/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the device reports a network.
final onlineProvider = StreamProvider<bool>(
  (ref) => ref.watch(watchOnlineProvider)(),
);
