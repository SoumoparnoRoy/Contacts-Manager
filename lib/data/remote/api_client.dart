import 'dart:io';

import 'package:contacts_manager/domain/failure.dart';
import 'package:dio/dio.dart';

Dio buildDio() => Dio(
  BaseOptions(
    baseUrl: 'https://dummyjson.com',
    connectTimeout: const Duration(seconds: 10),
    sendTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
  ),
);

Failure failureFromDio(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const TimeoutFailure();
    case DioExceptionType.connectionError:
      return const NetworkFailure();
    case DioExceptionType.cancel:
      return const CancelledFailure();
    case DioExceptionType.badResponse:
      final status = e.response?.statusCode;
      return status == 404 ? const NotFoundFailure() : ServerFailure(status);
    case DioExceptionType.badCertificate:
    case DioExceptionType.unknown:
      // A dropped connection mid-response surfaces here as a SocketException.
      return e.error is SocketException
          ? const NetworkFailure()
          : UnknownFailure(e.error ?? e);
  }
}
