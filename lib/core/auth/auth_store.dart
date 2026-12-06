import 'package:shared_preferences/shared_preferences.dart';

/// 本地登录态持久化存储。
class AuthStore {
  AuthStore._internal();
  static final AuthStore instance = AuthStore._internal();

  static const _tokenKey = 'auth_token';

  String? _token;

  bool get isLoggedIn => _token != null && _token!.isNotEmpty;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
  }

  Future<void> saveToken(String token) async {
    _token = token;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  Future<void> clear() async {
    _token = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }
}