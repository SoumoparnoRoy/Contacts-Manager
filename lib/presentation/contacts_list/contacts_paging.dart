import 'dart:async';

import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/presentation/common/online_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'contacts_paging.freezed.dart';

/// The rows the list shows. Paging only fills the database behind this.
final contactsProvider = StreamProvider<List<Contact>>(
  (ref) => ref.watch(watchContactsProvider)(),
);

final contactsPagingProvider =
    NotifierProvider<ContactsPagingNotifier, ContactsPaging>(
      ContactsPagingNotifier.new,
    );

@freezed
abstract class ContactsPaging with _$ContactsPaging {
  const ContactsPaging._();

  /// [nextSkip] counts server rows already fetched. It isn't the number of
  /// rows in the database, which also holds local creates and search results.
  const factory ContactsPaging({
    @Default(0) int nextSkip,
    @Default(true) bool hasMore,
    @Default(false) bool isLoading,
    Failure? failure,
  }) = _ContactsPaging;

  bool get hasLoadedAPage => nextSkip > 0;
}

class ContactsPagingNotifier extends Notifier<ContactsPaging> {
  @override
  ContactsPaging build() {
    // A page that failed for want of a connection loads again once there is
    // one, so the first launch offline doesn't wait on a tap of Retry.
    ref.listen(onlineProvider, (previous, next) {
      final failure = state.failure;
      if (next.value == true &&
          previous?.value != true &&
          (failure is NetworkFailure || failure is TimeoutFailure)) {
        unawaited(loadMore());
      }
    });
    // State can't change during build, so the first page starts right after.
    Future.microtask(loadMore);
    return const ContactsPaging();
  }

  /// Fetches the next page, or retries the one that failed.
  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore) return;
    await _load(skip: state.nextSkip);
  }

  /// Re-syncs page one. Returns the failure, if any, so the caller can say so.
  Future<Failure?> refresh() async {
    if (state.isLoading) return null;
    return _load(skip: 0);
  }

  Future<Failure?> _load({required int skip}) async {
    state = state.copyWith(isLoading: true, failure: null);
    final loadPage = ref.read(loadContactsPageProvider);
    try {
      final hasMore = await loadPage(skip: skip);
      if (!ref.mounted) return null;
      final end = skip + loadPage.pageSize;
      // A refresh of page one leaves the paging position alone once the user
      // has scrolled past it.
      state = end < state.nextSkip
          ? state.copyWith(isLoading: false)
          : ContactsPaging(nextSkip: end, hasMore: hasMore);
      return null;
    } on Failure catch (failure) {
      // A failed refresh over a loaded list is only reported to the caller:
      // the footer's Retry fetches the next page, not page one.
      final keep = skip == 0 && state.hasLoadedAPage ? null : failure;
      if (ref.mounted) {
        state = state.copyWith(isLoading: false, failure: keep);
      }
      return failure;
    }
  }
}
