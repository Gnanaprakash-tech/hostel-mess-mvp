/// The app talks ONLY to its own website's server file (/api/...).
/// It contains no database address and no key. Leave apiBase empty.
class AppConfig {
  static const String apiBase = String.fromEnvironment('API_BASE', defaultValue: '');
  static const bool isConfigured = true;
}
