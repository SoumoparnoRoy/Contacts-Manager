import 'package:contacts_manager/presentation/common/match_range.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('finds the query ignoring case', () {
    expect(matchRange('Emily Johnson', 'JOHN'), (6, 10));
  });

  test('returns null when the query is absent or empty', () {
    expect(matchRange('Emily Johnson', 'zqx'), isNull);
    expect(matchRange('Emily Johnson', ''), isNull);
  });

  test('marks an email before the @ only, unless the query has one', () {
    const email = 'lucas.son@x.dummyjson.com';
    expect(emailMatchRange(email, 'son'), (6, 9));
    expect(emailMatchRange(email, 'dummy'), isNull);
    expect(emailMatchRange(email, 'son@x'), (6, 11));
  });
}
