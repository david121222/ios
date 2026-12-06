import 'dart:async';

import 'package:flutter/material.dart';

/// 语言控制器：持久化用户选择的语言，支持英文（主）和中文（辅）。
class LocaleController {
  LocaleController._internal();
  static final LocaleController instance = LocaleController._internal();

  static const _localeKey = 'selected_locale';

  final _locale = ValueNotifier<Locale>(const Locale('en', 'US'));

  ValueListenable<Locale> get valueListenable => _locale;

  /// 支持的语言列表：英文优先，中文次之。
  static const List<Locale> supported = [
    Locale('en', 'US'),
    Locale('zh', 'CN'),
  ];

  Locale get current => _locale.value;

  Future<void> load() async {
    // TODO: 从 SharedPreferences 读取保存的语言
    _locale.value = const Locale('en', 'US');
  }

  Future<void> setLocale(Locale locale) async {
    _locale.value = locale;
    // TODO: 持久化到 SharedPreferences
  }
}