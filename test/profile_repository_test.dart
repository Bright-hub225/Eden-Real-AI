import 'package:flutter_test/flutter_test.dart';

import 'package:eden_bible/features/profile/domain/profile.dart';
import 'package:eden_bible/features/profile/domain/profile_error.dart';

void main() {
  group('Profile repository contract mapping', () {
    test('maps canonical Supabase columns without leaking database names', () {
      final profile = Profile.fromSupabaseMap({
        'id': 'user-1',
        'display_name': 'Reader',
        'avatar_url': null,
        'role': 'user',
        'account_status': 'suspended',
        'email': 'reader@example.com',
        'created_at': '2026-09-01T00:00:00Z',
        'updated_at': '2026-09-02T00:00:00Z',
        'last_seen_at': null,
      });

      expect(profile.displayName, 'Reader');
      expect(profile.accountStatus, 'suspended');
      expect(profile.createdAt, DateTime.utc(2026, 9, 1));
    });

    test('rejects malformed identity data', () {
      expect(
        () => Profile.fromSupabaseMap({'id': 'user-1', 'role': 3}),
        throwsA(isA<ProfileException>()),
      );
    });

    test('accepts legacy rows only at the mapper boundary', () {
      final profile = Profile.fromSupabaseMap({'id': 'user-1', 'full_name': 'Legacy Reader', 'role': 'user', 'is_active': false});

      expect(profile.displayName, 'Legacy Reader');
      expect(profile.accountStatus, 'inactive');
    });
  });
}
