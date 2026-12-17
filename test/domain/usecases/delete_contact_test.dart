import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/domain/usecases/delete_contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements ContactsRepository {}

void main() {
  late _MockRepository repository;

  setUp(() => repository = _MockRepository());

  test('deletes the contact through the repository', () async {
    when(() => repository.deleteContact(any())).thenAnswer((_) async {});

    await DeleteContact(repository)(-4);

    verify(() => repository.deleteContact(-4)).called(1);
  });

  test("passes the repository's failure on to the caller", () {
    when(() => repository.deleteContact(any()))
        .thenThrow(const UnknownFailure('disk full'));

    expect(() => DeleteContact(repository)(7), throwsA(isA<UnknownFailure>()));
  });
}
