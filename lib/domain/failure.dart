import 'package:contacts_manager/domain/entities/contact_rules.dart';

/// Everything the data layer can fail with. Callers switch over these instead
/// of catching dio or drift exceptions, so no layer above data imports either.
sealed class Failure implements Exception {
  const Failure();
}

/// No route to the server: airplane mode, no signal, DNS failure.
final class NetworkFailure extends Failure {
  const NetworkFailure();
}

/// The server didn't answer within the client's timeouts.
final class TimeoutFailure extends Failure {
  const TimeoutFailure();
}

/// The server answered with an error status other than 404.
final class ServerFailure extends Failure {
  const ServerFailure(this.statusCode);

  final int? statusCode;
}

/// The record doesn't exist, on the server (404) or in the local database.
final class NotFoundFailure extends Failure {
  const NotFoundFailure();
}

/// The request was cancelled because a newer one replaced it.
final class CancelledFailure extends Failure {
  const CancelledFailure();
}

final class UnknownFailure extends Failure {
  const UnknownFailure(this.cause);

  final Object cause;
}

/// A contact that breaks `ContactRules`. The form checks first, so this only
/// stops a caller that skipped it.
final class InvalidContactFailure extends Failure {
  const InvalidContactFailure(this.problems);

  final Map<DraftField, DraftProblem> problems;
}
