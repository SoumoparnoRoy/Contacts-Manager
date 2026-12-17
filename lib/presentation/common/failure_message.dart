import 'package:contacts_manager/domain/failure.dart';

/// The one place a `Failure` becomes text. The switch is exhaustive, so a new
/// failure type doesn't compile until it has a message.
String failureMessage(Failure failure) => switch (failure) {
  NetworkFailure() => "You're offline. Check your connection and try again.",
  TimeoutFailure() => 'The server took too long to answer. Try again.',
  ServerFailure() => 'The server had a problem. Try again later.',
  NotFoundFailure() => 'That contact no longer exists.',
  CancelledFailure() => 'The request was cancelled.',
  InvalidContactFailure() => 'Check the highlighted fields.',
  UnknownFailure() => 'Something went wrong. Try again.',
};
