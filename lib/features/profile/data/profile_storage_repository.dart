import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

class ProfileStorageRepository {
  ProfileStorageRepository(this._client, {this.bucket = 'avatars'});

  final SupabaseClient _client;
  final String bucket;

  Future<String> uploadAvatar({required String userId, required Uint8List bytes, String contentType = 'image/jpeg'}) async {
    final path = '$userId/avatar';
    await _client.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType, upsert: true));
    return _client.storage.from(bucket).getPublicUrl(path);
  }

  Future<void> removeAvatar(String userId) => _client.storage.from(bucket).remove(['$userId/avatar']).then((_) {});
}