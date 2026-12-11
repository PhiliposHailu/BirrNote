import 'dart:io';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../../core/database/database_provider.dart';

class CloudSyncService {
  final Ref _ref;
  GoogleSignInAccount? _currentAccount;

  CloudSyncService(this._ref);

  Future<void> init() async {
    await GoogleSignIn.instance.initialize();
  }

  Future<GoogleSignInAccount?> signIn() async {
    try {
      await init();
      final account = await GoogleSignIn.instance.authenticate();
      _currentAccount = account;

      await account.authorizationClient.authorizeScopes([
        drive.DriveApi.driveAppdataScope,
      ]);

      return account;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Google Auth Error (${e.runtimeType})');
      }
      return null;
    }
  }

  Future<bool> backupDatabase() async {
    try {
      await init();

      var account = _currentAccount;
      account ??= await GoogleSignIn.instance
          .attemptLightweightAuthentication();
      _currentAccount = account;

      if (account == null) {
        account = await signIn();
        if (account == null) return false;
      }

      const scopes = [drive.DriveApi.driveAppdataScope];
      final authorization = await account.authorizationClient.authorizeScopes(
        scopes,
      );
      final httpClient = authorization.authClient(scopes: scopes);
      try {
        final driveApi = drive.DriveApi(httpClient);

        // Flush WAL frames into the main SQLite file before reading bytes.
        await _ref.read(databaseProvider).checkpointWal();

        final dbFolder = await getApplicationDocumentsDirectory();
        final localFile = File(p.join(dbFolder.path, 'birr_note_db.sqlite'));
        if (!localFile.existsSync()) return false;

        final fileList = await driveApi.files.list(
          spaces: 'appDataFolder',
          q: "name = 'birr_note_db.sqlite'",
        );

        final media = drive.Media(localFile.openRead(), localFile.lengthSync());

        if (fileList.files != null && fileList.files!.isNotEmpty) {
          final existingFileId = fileList.files!.first.id!;
          await driveApi.files.update(
            drive.File(),
            existingFileId,
            uploadMedia: media,
          );
        } else {
          final driveFile = drive.File()
            ..name = 'birr_note_db.sqlite'
            ..parents = ['appDataFolder'];
          await driveApi.files.create(driveFile, uploadMedia: media);
        }

        return true;
      } finally {
        httpClient.close();
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Backup Error (${e.runtimeType})');
      }
      return false;
    }
  }

  Future<bool> restoreDatabase() async {
    File? tempFile;
    try {
      await init();

      var account = _currentAccount;
      account ??= await GoogleSignIn.instance
          .attemptLightweightAuthentication();
      _currentAccount = account;

      if (account == null) {
        account = await signIn();
        if (account == null) return false;
      }

      const scopes = [drive.DriveApi.driveAppdataScope];
      final authorization = await account.authorizationClient.authorizeScopes(
        scopes,
      );
      final httpClient = authorization.authClient(scopes: scopes);
      try {
        final driveApi = drive.DriveApi(httpClient);

        final fileList = await driveApi.files.list(
          spaces: 'appDataFolder',
          q: "name = 'birr_note_db.sqlite'",
        );

        if (fileList.files == null || fileList.files!.isEmpty) {
          return false;
        }

        final fileId = fileList.files!.first.id!;
        final drive.Media media =
            await driveApi.files.get(
                  fileId,
                  downloadOptions: drive.DownloadOptions.fullMedia,
                )
                as drive.Media;

        final dbFolder = await getApplicationDocumentsDirectory();
        final localPath = p.join(dbFolder.path, 'birr_note_db.sqlite');
        tempFile = File('$localPath.tmp');

        final sink = tempFile.openWrite();
        await media.stream.forEach((bytes) {
          sink.add(bytes);
        });
        await sink.flush();
        await sink.close();

        // Verify SQLite magic header ("SQLite format 3\0") before touching live DB
        final validHeader = await _hasValidSqliteHeader(tempFile);
        if (!validHeader) {
          if (tempFile.existsSync()) await tempFile.delete();
          return false;
        }

        // Close live Drift DB connection and purge sidecar WAL/SHM files before swap
        await _ref.read(databaseProvider).close();

        for (final suffix in ['-wal', '-shm']) {
          final sidecar = File('$localPath$suffix');
          if (sidecar.existsSync()) {
            await sidecar.delete();
          }
        }

        final targetFile = File(localPath);
        if (targetFile.existsSync()) {
          await targetFile.delete();
        }
        await tempFile.rename(localPath);

        // Reopen fresh database instance across Riverpod listeners immediately
        _ref.invalidate(databaseProvider);

        return true;
      } finally {
        httpClient.close();
      }
    } catch (e) {
      if (tempFile != null && tempFile.existsSync()) {
        try {
          await tempFile.delete();
        } catch (_) {
          // Best-effort temp cleanup
        }
      }
      if (kDebugMode) {
        debugPrint('Restore Error (${e.runtimeType})');
      }
      return false;
    }
  }

  Future<bool> _hasValidSqliteHeader(File file) async {
    if (!file.existsSync()) return false;
    final length = await file.length();
    if (length < 100) return false;
    final header = await file
        .openRead(0, 16)
        .fold<List<int>>(<int>[], (acc, chunk) => acc..addAll(chunk));
    if (header.length < 16) return false;
    const expected = [
      0x53,
      0x51,
      0x4c,
      0x69,
      0x74,
      0x65,
      0x20,
      0x66,
      0x6f,
      0x72,
      0x6d,
      0x61,
      0x74,
      0x20,
      0x33,
      0x00,
    ];
    for (int i = 0; i < 16; i++) {
      if (header[i] != expected[i]) return false;
    }
    return true;
  }

  Future<void> signOut() async {
    await GoogleSignIn.instance.disconnect();
    _currentAccount = null;
  }

  GoogleSignInAccount? get currentUser => _currentAccount;
}

final cloudSyncProvider = Provider<CloudSyncService>((ref) {
  return CloudSyncService(ref);
});
