abstract final class AppConfig {
  static const appVersion = '0.1.0';
  static const databaseAsset = 'assets/database/EDEN_BIBLE_FINAL_RESEARCH_1.0.db';

  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const edenGatewayUrl = String.fromEnvironment('EDEN_GATEWAY_URL');

  static bool get hasSupabaseConfig => supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;
  static bool get hasEdenGatewayConfig => edenGatewayUrl.isNotEmpty;
  static bool get isRelease => const bool.fromEnvironment('dart.vm.product');
}
