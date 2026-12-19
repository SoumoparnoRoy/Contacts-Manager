import 'package:contacts_manager/data/providers.dart';
import 'package:contacts_manager/presentation/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ContactsApp extends ConsumerWidget {
  const ContactsApp({super.key});

  // One fixed seed for both themes; the app follows the system's light or
  // dark setting.
  static const _seed = Color(0xFFA0762A);

  static ThemeData theme(Brightness brightness) => ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: _seed, brightness: brightness),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watching the engine here starts it with the app and keeps it running
    // until the app goes away; no screen has to remember to.
    ref.watch(syncEngineProvider);
    return MaterialApp.router(
      title: 'Contacts',
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      routerConfig: ref.watch(routerProvider),
    );
  }
}
