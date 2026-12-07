import 'dart:async';
import 'package:flutter/services.dart';

/// VPN 连接状态。
enum VpnStatus {
  disconnected,
  connecting,
  connected,
  disconnecting,
  invalid,
  unknown,
}

/// VPN 服务抽象：通过平台通道与 iOS 原生 NEVPNManager 通信。
abstract class VpnService {
  VpnStatus get status;
  String get statusText;
  bool get isConnected;
  bool get isConnecting;

  Future<void> configure(String server, int port);
  Future<void> connect();
  Future<void> disconnect();
  Future<void> load();
}

/// 默认实现：使用 MethodChannel 与 iOS 原生代码通信。
class VpnServiceImpl implements VpnService {
  static const MethodChannel _channel = MethodChannel('com.vpn.ios/vpn');

  VpnStatus _status = VpnStatus.disconnected;
  String _statusText = '未连接';
  bool _isConnecting = false;

  VpnServiceImpl() {
    _channel.setMethodCallHandler(_handleMethod);
  }

  @override
  VpnStatus get status => _status;

  @override
  String get statusText => _statusText;

  @override
  bool get isConnected => _status == VpnStatus.connected;

  @override
  bool get isConnecting => _isConnecting;

  Future<dynamic> _handleMethod(MethodCall call) async {
    switch (call.method) {
      case 'onStatusChanged':
        _updateStatus(call.arguments as String? ?? '1');
        break;
      case 'onVpnPermissionGranted':
        // VPN 权限已开通（包括系统设置里手动开启）
        _onVpnPermissionGranted?.call();
        break;
    }
    return null;
  }

  /// VPN 权限开通回调
  VoidCallback? _onVpnPermissionGranted;

  /// 监听 VPN 权限开通（系统设置或 App 内开启 VPN 时触发）
  void onVpnPermissionGranted(VoidCallback callback) {
    _onVpnPermissionGranted = callback;
  }

  /// 查询 VPN 权限是否已开通
  Future<bool> checkVpnPermission() async {
    return await _channel.invokeMethod('checkVpnPermission') as bool;
  }

  /// 打开 iPhone 系统 VPN 设置页面
  Future<void> openVPNSettings() async {
    await _channel.invokeMethod('openVPNSettings');
  }

  /// NEVPNConnectionStatus 原始值映射
  /// 0=invalid, 1=disconnected, 2=connecting, 3=connected, 4=disconnecting, 5=reasserting, 6=none
  void _updateStatus(String rawStatus) {
    final code = int.tryParse(rawStatus) ?? 1;
    switch (code) {
      case 3:
        _status = VpnStatus.connected;
        _statusText = '已连接';
        break;
      case 2:
        _status = VpnStatus.connecting;
        _statusText = '正在连接...';
        break;
      case 4:
        _status = VpnStatus.disconnecting;
        _statusText = '正在断开...';
        break;
      case 1:
        _status = VpnStatus.disconnected;
        _statusText = '未连接';
        break;
      case 0:
        _status = VpnStatus.invalid;
        _statusText = '配置无效';
        break;
      default:
        _status = VpnStatus.unknown;
        _statusText = '未知状态';
        break;
    }
    _isConnecting = _status == VpnStatus.connecting ||
        _status == VpnStatus.disconnecting;
  }

  @override
  Future<void> configure(String server, int port) async {
    await _channel.invokeMethod('configure', <String, dynamic>{
      'server': server,
      'port': port,
    });
  }

  @override
  Future<void> connect() async {
    await _channel.invokeMethod('connect');
  }

  @override
  Future<void> disconnect() async {
    await _channel.invokeMethod('disconnect');
  }

  @override
  Future<void> load() async {
    await _channel.invokeMethod('load');
  }

  /// 查询当前 VPN 连接状态（原始值字符串）
  Future<String> queryStatus() async {
    return await _channel.invokeMethod('status') as String;
  }
}