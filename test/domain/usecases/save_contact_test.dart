import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/contact_rules.dart';
import 'package:contacts_manager/domain/failure.dart';
import 'package:contacts_manager/domain/repositories/contacts_repository.dart';
import 'package:contacts_manager/domain/usecases/create_contact.dart';
import 'package:contacts_manager/domain/usecases/update_contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepository extends Mock implements ContactsRepository {}

const _typed = ContactDraft(
  firstName: '  Ada ',
  lastName: ' Lovelace',
  email: 'ada@example.com ',
  phone: ' +44 20 7946 0958',
);

const _stored = ContactDraft(
  firstName: 'Ada',
  lastName: 'Lovelace',
  email: 'ada@example.com',
  phone: '+44 20 7946 0958',
);

void main() {
  late _MockRepository repository;

  setUpAll(() => registerFallbackValue(_stored));
  setUp(() => repository = _MockRepository());

  group('CreateContact', () {
    test('stores the trimmed draft and returns the local id', () async {
      when(() => repository.createContact(any())).thenAnswer((_) async => -1);

      expect(await CreateContact(repository)(_typed), -1);
      verify(() => repository.createContact(_stored)).called(1);
    });

    test('refuses a draft that breaks the rules, storing nothing', () {
      expect(
        () => CreateContact(repository)(_typed.copyWith(phone: '', email: '')),
        throwsA(
          isA<InvalidContactFailure>().having((f) => f.problems, 'problems', {
            DraftField.email: DraftProblem.missing,
            DraftField.phone: DraftProblem.missing,
          }),
        ),
      );
      verifyNever(() => repository.createContact(any()));
    });
  });

  group('UpdateContact', () {
    test('stores the trimmed draft for that id', () async {
      when(() => repository.updateContact(any(), any()))
          .thenAnswer((_) async {});

      await UpdateContact(repository)(7, _typed);
      verify(() => repository.updateContact(7, _stored)).called(1);
    });

    test('refuses an invalid email, storing nothing', () {
      expect(
        () => UpdateContact(repository)(7, _typed.copyWith(email: 'ada@')),
        throwsA(isA<InvalidContactFailure>()),
      );
      verifyNever(() => repository.updateContact(any(), any()));
    });

    test('passes on a failure from the repository', () {
      when(() => repository.updateContact(any(), any()))
          .thenThrow(const NotFoundFailure());

      expect(
        () => UpdateContact(repository)(7, _typed),
        throwsA(isA<NotFoundFailure>()),
      );
    });
  });
}
