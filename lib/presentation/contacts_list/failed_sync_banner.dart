import 'package:contacts_manager/presentation/common/retry_sync.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shown while any contact is marked failed. It is the only place a failed
/// delete shows, because a deleted contact's row is already hidden.
class FailedSyncBanner extends ConsumerWidget {
  const FailedSyncBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(failedSyncCountProvider).value ?? 0;
    if (count == 0) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onErrorContainer;
    final text = theme.textTheme.bodyMedium?.copyWith(color: foreground);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Semantics(
        liveRegion: true,
        child: Material(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, size: 20, color: foreground),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        count == 1
                            ? "1 change couldn't sync"
                            : "$count changes couldn't sync",
                        style: text?.copyWith(fontWeight: FontWeight.w500),
                      ),
                      Text("They're saved on this device.", style: text),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => retryFailedSync(context, ref),
                  style: TextButton.styleFrom(foregroundColor: foreground),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
