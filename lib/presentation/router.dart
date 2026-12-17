import 'package:contacts_manager/presentation/contact_detail/contact_detail_screen.dart';
import 'package:contacts_manager/presentation/contact_form/contact_form_screen.dart';
import 'package:contacts_manager/presentation/contact_search/contact_search_screen.dart';
import 'package:contacts_manager/presentation/contacts_list/contacts_list_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

abstract final class AppRoutes {
  static const contacts = '/';
  static const search = '/search';
  static const create = '/contacts/new';

  // Local ids are negative, so the id segment can start with a minus sign.
  static String detail(int id) => '/contacts/$id';
  static String edit(int id) => '/contacts/$id/edit';
}

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    routes: [
      GoRoute(
        path: AppRoutes.contacts,
        builder: (context, state) => const ContactsListScreen(),
        routes: [
          // Nested under the list, so back from any of them returns to it.
          GoRoute(
            path: 'search',
            builder: (context, state) => const ContactSearchScreen(),
          ),
          // Before ':id', so "new" never reaches the id parser.
          GoRoute(
            path: 'contacts/new',
            builder: (context, state) => const ContactFormScreen(),
          ),
          GoRoute(
            path: 'contacts/:id',
            builder: (context, state) =>
                _withId(state, (id) => ContactDetailScreen(id: id)),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (context, state) =>
                    _withId(state, (id) => ContactFormScreen(contactId: id)),
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// A malformed id (a hand-typed link) shows the deleted-contact screen.
Widget _withId(GoRouterState state, Widget Function(int id) build) =>
    build(int.tryParse(state.pathParameters['id'] ?? '') ?? 0);
