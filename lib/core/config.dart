import 'package:shared_preferences/shared_preferences.dart';

/// 后端基础 URL 持久化配置。
class AppConfig {
  AppConfig._internal();
  static final AppConfig instance = AppConfig._internal();

  static const _baseUrlKey = 'backend_base_url';

  String? _baseUrl;

  String? get baseUrl => _baseUrl;

  Future<void> loadBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    _baseUrl = prefs.getString(_baseUrlKey);
  }

  Future<void> saveBaseUrl(String url) async {
    _baseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, url);
  }
}