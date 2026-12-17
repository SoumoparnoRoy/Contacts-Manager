import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:contacts_manager/data/remote/api_client.dart';
import 'package:contacts_manager/data/remote/contacts_remote_data_source.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers every request with [respond] instead of going to the network.
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.respond);

  final ResponseBody Function(RequestOptions options) respond;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  late _StubAdapter adapter;
  late ContactsRemoteDataSource source;

  void serve(ResponseBody Function(RequestOptions options) respond) {
    adapter = _StubAdapter(respond);
    source = ContactsRemoteDataSource(buildDio()..httpClientAdapter = adapter);
  }

  test(
    'asks for one page, sorted by first name, of only the fields it needs',
    () async {
      serve(
        (_) => _json({
          'users': [
            // dummyjson can leave fields out or send null.
            {'id': 1, 'firstName': 'Emily', 'phone': null},
          ],
          'total': 208,
          'skip': 20,
          'limit': 1,
        }),
      );

      final page = await source.fetchPage(skip: 20, limit: 1);

      final params = adapter.lastRequest!.queryParameters;
      expect(params['skip'], 20);
      expect(params['limit'], 1);
      expect(params['sortBy'], 'firstName');
      expect(params['order'], 'asc');
      expect(params['select'], 'firstName,lastName,email,phone,image');
      final user = page.users.single;
      expect(user.firstName, 'Emily');
      expect(user.lastName, '');
      expect(user.phone, '');
      expect(page.total, 208);
    },
  );

  test('a 404 maps to NotFoundFailure', () async {
    serve((_) => _json({'message': 'not found'}, 404));

    await expectLater(
      source.fetchPage(skip: 0, limit: 20),
      throwsA(isA<NotFoundFailure>()),
    );
  });

  test('a server error maps to ServerFailure with its status', () async {
    serve((_) => _json({'message': 'down'}, 503));

    await expectLater(
      source.fetchPage(skip: 0, limit: 20),
      throwsA(
        isA<ServerFailure>().having((f) => f.statusCode, 'statusCode', 503),
      ),
    );
  });

  test('a body of the wrong shape maps to UnknownFailure', () async {
    serve((_) => _json({'message': 'maintenance'}));

    await expectLater(
      source.fetchPage(skip: 0, limit: 20),
      throwsA(isA<UnknownFailure>()),
    );
  });

  test('a dropped connection maps to NetworkFailure', () async {
    serve((_) => throw const SocketException('Connection reset by peer'));

    await expectLater(
      source.search('emily', limit: 20),
      throwsA(isA<NetworkFailure>()),
    );
  });

  test('every timeout kind maps to TimeoutFailure', () {
    for (final type in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
      DioExceptionType.transformTimeout,
    ]) {
      final e = DioException(requestOptions: RequestOptions(), type: type);
      expect(failureFromDio(e), isA<TimeoutFailure>(), reason: '$type');
    }
  });
}
