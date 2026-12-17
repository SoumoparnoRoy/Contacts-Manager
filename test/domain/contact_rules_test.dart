import 'package:contacts_manager/domain/entities/contact.dart';
import 'package:contacts_manager/domain/entities/contact_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _valid = ContactDraft(
  firstName: 'Ada',
  lastName: '',
  email: '',
  phone: '+44 20 7946 0958',
);

DraftProblem? problemWith(DraftField field, ContactDraft draft) =>
    ContactRules.check(draft)[field];

void main() {
  test('first name and phone are enough', () {
    expect(ContactRules.check(_valid), isEmpty);
  });

  test('a first name of only spaces is missing', () {
    expect(
      problemWith(DraftField.firstName, _valid.copyWith(firstName: '   ')),
      DraftProblem.missing,
    );
  });

  group('email', () {
    test('may be left empty', () {
      expect(problemWith(DraftField.email, _valid), isNull);
    });

    for (final email in [
      'ada@example.com',
      'ada.lovelace+notes@mail.example.co.uk',
      '  ada@example.com  ',
    ]) {
      test('accepts "$email"', () {
        final draft = _valid.copyWith(email: email);
        expect(problemWith(DraftField.email, draft), isNull);
      });
    }

    for (final email in [
      'ada',
      'ada@example',
      'ada@@example.com',
      'ada@ex@ample.com',
      'ada lovelace@example.com',
      'ada@example.',
      'ada@.com',
      '@example.com',
    ]) {
      test('rejects "$email"', () {
        final draft = _valid.copyWith(email: email);
        expect(problemWith(DraftField.email, draft), DraftProblem.invalid);
      });
    }
  });

  group('phone or email', () {
    test('both empty is rejected, on both fields', () {
      final draft = _valid.copyWith(phone: ' ', email: '');
      expect(ContactRules.check(draft), {
        DraftField.email: DraftProblem.missing,
        DraftField.phone: DraftProblem.missing,
      });
    });

    test('phone only is accepted', () {
      expect(ContactRules.check(_valid.copyWith(email: '')), isEmpty);
    });

    test('email only is accepted', () {
      final draft = _valid.copyWith(phone: '', email: 'ada@example.com');
      expect(ContactRules.check(draft), isEmpty);
    });

    test('a valid phone does not excuse an invalid email', () {
      final draft = _valid.copyWith(email: 'ada@example');
      expect(ContactRules.check(draft), {
        DraftField.email: DraftProblem.invalid,
      });
    });

    test('a valid email does not excuse an invalid phone', () {
      final draft = _valid.copyWith(phone: '12-34', email: 'ada@example.com');
      expect(ContactRules.check(draft), {
        DraftField.phone: DraftProblem.invalid,
      });
    });
  });

  group('phone', () {
    for (final phone in [
      '1234567',
      '123456789012345',
      '+1 (555) 010-0100',
      '+81 965-431-3024',
    ]) {
      test('accepts "$phone"', () {
        final draft = _valid.copyWith(phone: phone);
        expect(problemWith(DraftField.phone, draft), isNull);
      });
    }

    for (final phone in [
      '123456',
      '1234567890123456',
      '555-CALL-NOW',
      '12+34567890',
      '++1 555 010 0100',
      '+1 555.010.0100',
      '(-) ()',
    ]) {
      test('rejects "$phone"', () {
        final draft = _valid.copyWith(phone: phone);
        expect(problemWith(DraftField.phone, draft), DraftProblem.invalid);
      });
    }
  });

  test('normalize trims every field', () {
    const draft = ContactDraft(
      firstName: ' Ada ',
      lastName: ' Lovelace ',
      email: ' ada@example.com ',
      phone: ' 1234567 ',
    );
    expect(
      ContactRules.normalize(draft),
      const ContactDraft(
        firstName: 'Ada',
        lastName: 'Lovelace',
        email: 'ada@example.com',
        phone: '1234567',
      ),
    );
  });
}
