import 'package:contacts_manager/data/remote/api_client.dart';
import 'package:contacts_manager/data/remote/models/user_dto.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:dio/dio.dart';

class ContactsRemoteDataSource {
  ContactsRemoteDataSource(this._dio);

  final Dio _dio;

  // A full dummyjson user carries fake passwords, SSNs and bank details;
  // asking for only these fields keeps them off the device.
  static const _fields = 'firstName,lastName,email,phone,image';

  /// Pages come sorted by first name, so the list's letter groups fill in
  /// order as pages arrive. dummyjson breaks ties by id, which keeps page
  /// boundaries stable between calls.
  Future<UsersPageDto> fetchPage({required int skip, required int limit}) =>
      _getPage('/users', {
        'skip': skip,
        'limit': limit,
        'sortBy': 'firstName',
        'order': 'asc',
      });

  Future<UsersPageDto> search(
    String query, {
    required int limit,
    CancelToken? cancelToken,
  }) => _getPage('/users/search', {
    'q': query,
    'limit': limit,
  }, cancelToken: cancelToken);

  Future<UsersPageDto> _getPage(
    String path,
    Map<String, Object> params, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: {...params, 'select': _fields},
        cancelToken: cancelToken,
      );
      return UsersPageDto.fromJson(response.data!);
    } on DioException catch (e) {
      throw failureFromDio(e);
    } on TypeError catch (e) {
      // A body of the wrong shape (a captive portal's HTML, a missing field)
      // fails json_serializable's casts.
      throw UnknownFailure(e);
    }
  }
}
