import 'package:contacts_manager/presentation/contact_search/contact_search_screen.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_list_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class AppRoutes {
  static const contacts = '/';
  static const search = '/search';
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: AppRoutes.contacts,
        builder: (context, state) => const ContactsListScreen(),
        routes: [
          // Nested under the list, so back from search returns to it.
          GoRoute(
            path: 'search',
            builder: (context, state) => const ContactSearchScreen(),
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
