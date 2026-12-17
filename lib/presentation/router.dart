import 'package:contacts_manager/presentation/contacts_list/contacts_list_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class AppRoutes {
  static const contacts = '/';
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: AppRoutes.contacts,
        builder: (context, state) => const ContactsListScreen(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
