abstract final class AuthConfig {
  /// Only Google accounts on this domain may sign in (spec: "Is Company Domain?").
  static const allowedGoogleDomain = 'graduate.utm.my';

  /// Web OAuth 2.0 client ID from google-services.json (client_type 3) so
  /// GoogleSignIn on Android always issues an ID token for Firebase Auth.
  static const googleServerClientId =
      '505303080948-gp7sktv8hvfo2l3g9ugs7cvpob59geeh.apps.googleusercontent.com';

  /// TODO(config): replace with the real IT department contact before release.
  static const itSupportEmail = 'itsupport@utm.my';

  static bool isAllowedGoogleEmail(String email) =>
      email.trim().toLowerCase().endsWith('@$allowedGoogleDomain');
}
