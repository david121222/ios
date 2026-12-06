import 'package:flutter/material.dart';

/// 会话守卫：在全局导航器上拦截会话失效错误，清空登录态并跳回登录页。
class SessionGuard {
  SessionGuard._internal();
  static final SessionGuard instance = SessionGuard._internal();

  GlobalKey<NavigatorState>? _navigatorKey;
  WidgetBuilder? _loginPageBuilder;

  void attach({
    required GlobalKey<NavigatorState> navigatorKey,
    required WidgetBuilder loginPageBuilder,
  }) {
    _navigatorKey = navigatorKey;
    _loginPageBuilder = loginPageBuilder;
  }

  /// 当检测到会话失效（如 401 / 10007 / 10008）时调用，强制跳回登录页。
  void handleSessionExpired() {
    _navigatorKey?.currentState?.pushReplacement(
      MaterialPageRoute(builder: _loginPageBuilder!),
    );
  }
}