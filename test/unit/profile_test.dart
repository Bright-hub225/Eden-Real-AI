import 'package:eden_bible/features/profile/domain/profile.dart';
import 'package:eden_bible/features/profile/domain/profile_error.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('profile maps role and presents supported status labels', () {
    const profile = Profile(id: 'user-1', displayName: 'Ada Lovelace', role: 'admin', accountStatus: 'active');

    expect(profile.isAdministrator, isTrue);
    expect(profile.roleLabel, 'Administrator');
    expect(profile.accountStatusLabel, 'Active account');
  });

  test('unknown role remains a non-admin and unknown status is safe', () {
    const profile = Profile(id: 'user-1', role: 'owner', accountStatus: 'pending');

    expect(profile.isAdministrator, isFalse);
    expect(profile.roleLabel, 'Role unavailable');
    expect(profile.accountStatusLabel, 'Account status unavailable');
  });

  test('display names are trimmed and bounded', () {
    expect(Profile.normalizeDisplayName('  Eden reader  '), 'Eden reader');
    expect(Profile.normalizeDisplayName(''), isNull);
    expect(Profile.normalizeDisplayName('   '), isNull);
    expect(Profile.normalizeDisplayName('a' * 81), isNull);
  });

  test('authentication failures are marked for safe session recovery', () {
    const failure = ProfileException(ProfileFailureKind.sessionExpired, 'Your session has expired.');

    expect(failure.requiresAuthentication, isTrue);
  });
}
