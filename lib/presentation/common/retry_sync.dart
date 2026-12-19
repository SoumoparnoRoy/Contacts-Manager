import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/common/failure_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final failedSyncCountProvider = StreamProvider.autoDispose<int>(
  (ref) => ref.watch(watchFailedSyncCountProvider)(),
);

/// The one retry path for the list banner and the detail's sync card: puts
/// the failed changes back in the queue, which wakes the sync engine. Only a
/// local write can fail here, so the message is the generic one.
Future<void> retryFailedSync(
  BuildContext context,
  WidgetRef ref, {
  int? contactId,
}) async {
  try {
    await ref.read(retryFailedSyncProvider)(contactId: contactId);
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(failureMessage(UnknownFailure(error)))),
      );
  }
}
