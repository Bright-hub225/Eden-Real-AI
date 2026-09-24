import 'package:flutter_test/flutter_test.dart';
import 'package:eden_bible/features/profile/domain/profile.dart';

void main() {
  group('Profile canonical mapping', () {
    test('maps Supabase profile columns to the app contract', () {
      final profile = Profile.fromSupabaseMap({
        'id': 'user-123',
        'display_name': 'Eden Reader',
        'avatar_url': 'https://example.com/avatar.png',
        'role': 'admin',
        'account_status': 'active',
        'email': 'reader@example.com',
        'created_at': '2026-09-01T00:00:00.000Z',
        'updated_at': '2026-09-14T00:00:00.000Z',
        'last_seen_at': '2026-09-14T10:00:00.000Z',
      });

      expect(profile.id, 'user-123');
      expect(profile.displayName, 'Eden Reader');
      expect(profile.avatarUrl, 'https://example.com/avatar.png');
      expect(profile.role, 'admin');
      expect(profile.accountStatus, 'active');
      expect(profile.email, 'reader@example.com');
      expect(profile.roleLabel, 'Administrator');
      expect(profile.accountStatusLabel, 'Active account');
    });

    test('rejects blank or oversized display names', () {
      expect(Profile.normalizeDisplayName('   '), isNull);
      expect(Profile.normalizeDisplayName('x' * 81), isNull);
      expect(Profile.normalizeDisplayName('  Eden Reader  '), 'Eden Reader');
    });
  });
}
