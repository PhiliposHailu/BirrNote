import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../../../../core/utils/locale_provider.dart';
import '../../data/cloud_sync_service.dart';

class CloudSyncTile extends ConsumerWidget {
  const CloudSyncTile({super.key});

  void _showSyncSheet(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      builder: (context) => const _CloudSyncSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authService = ref.watch(cloudSyncProvider);
    final isLoggedIn = authService.currentUser != null;

    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: Colors.lightBlue.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Icon(
          Icons.cloud_sync_outlined,
          color: Colors.lightBlue,
          size: 22,
        ),
      ),
      title: Text(
        ref.watch(trProvider('google_sync')),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text(
        isLoggedIn
            ? '${ref.watch(trProvider('logged_in_as'))} ${authService.currentUser!.email}'
            : ref.watch(trProvider('cloud_sync_subtitle')),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => _showSyncSheet(context, ref),
    );
  }
}

class _CloudSyncSheet extends ConsumerStatefulWidget {
  const _CloudSyncSheet();

  @override
  ConsumerState<_CloudSyncSheet> createState() => _CloudSyncSheetState();
}

class _CloudSyncSheetState extends ConsumerState<_CloudSyncSheet> {
  GoogleSignInAccount? _user;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _user = ref.read(cloudSyncProvider).currentUser;
  }

  Future<void> _handleSignIn() async {
    setState(() => _isLoading = true);
    final account = await ref.read(cloudSyncProvider).signIn();
    if (!mounted) return;
    setState(() {
      _user = account;
      _isLoading = false;
    });
  }

  Future<void> _handleSignOut() async {
    await ref.read(cloudSyncProvider).signOut();
    if (!mounted) return;
    setState(() {
      _user = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isLoggedIn = _user != null;
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              ref.watch(trProvider('google_drive_sync_title')),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              ref.watch(trProvider('google_drive_sync_desc')),
              style: TextStyle(
                color: colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),

            if (_isLoading)
              const Center(child: CircularProgressIndicator())
            else if (!isLoggedIn)
              FilledButton.icon(
                icon: const Icon(Icons.login),
                label: Text(ref.watch(trProvider('sign_in_google'))),
                onPressed: _handleSignIn,
              )
            else ...[
              Text(
                '${ref.watch(trProvider('connected_account'))} ${_user!.email}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      icon: const Icon(Icons.cloud_upload),
                      label: Text(ref.watch(trProvider('backup'))),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final sync = ref.read(cloudSyncProvider);
                        final startedText = ref.read(
                          trProvider('backup_started'),
                        );
                        final successText = ref.read(
                          trProvider('backup_success'),
                        );
                        final failedText = ref.read(
                          trProvider('backup_failed'),
                        );
                        Navigator.pop(context);
                        messenger.showSnackBar(
                          SnackBar(content: Text(startedText)),
                        );
                        final success = await sync.backupDatabase();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(success ? successText : failedText),
                            backgroundColor: success
                                ? Colors.green
                                : Colors.red,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.cloud_download),
                      label: Text(ref.watch(trProvider('restore'))),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final sync = ref.read(cloudSyncProvider);
                        final startedText = ref.read(
                          trProvider('restore_started'),
                        );
                        final successText = ref.read(
                          trProvider('restore_success'),
                        );
                        final failedText = ref.read(
                          trProvider('restore_failed'),
                        );
                        Navigator.pop(context);
                        messenger.showSnackBar(
                          SnackBar(content: Text(startedText)),
                        );
                        final success = await sync.restoreDatabase();
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(success ? successText : failedText),
                            backgroundColor: success
                                ? Colors.green
                                : Colors.red,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _handleSignOut,
                child: Text(
                  ref.watch(trProvider('sign_out')),
                  style: TextStyle(color: colorScheme.error),
                ),
              ),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
