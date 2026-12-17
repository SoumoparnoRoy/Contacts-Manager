import 'package:freezed_annotation/freezed_annotation.dart';

part 'user_dto.freezed.dart';
part 'user_dto.g.dart';

/// A dummyjson user, limited to the fields the app asks for with `select`.
/// Missing or null fields become empty strings so the UI never sees null.
@freezed
abstract class UserDto with _$UserDto {
  const factory UserDto({
    required int id,
    @Default('') String firstName,
    @Default('') String lastName,
    @Default('') String email,
    @Default('') String phone,
    @Default('') String image,
  }) = _UserDto;

  factory UserDto.fromJson(Map<String, dynamic> json) =>
      _$UserDtoFromJson(json);
}

@freezed
abstract class UsersPageDto with _$UsersPageDto {
  const factory UsersPageDto({
    required List<UserDto> users,
    required int total,
    required int skip,
    required int limit,
  }) = _UsersPageDto;

  factory UsersPageDto.fromJson(Map<String, dynamic> json) =>
      _$UsersPageDtoFromJson(json);
}
