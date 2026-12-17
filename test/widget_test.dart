import 'package:contacts_manager/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('app starts and shows its title', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: ContactsApp()));

    expect(find.text('Contacts'), findsOneWidget);
  });
}
