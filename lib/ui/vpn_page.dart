import 'package:flutter/material.dart';
import '../services/vpn_service.dart';
import 'vpn_binding_page.dart';
import 'settings_page.dart';

/// VPN 主页面：输入服务器地址与端口，点击按钮连接/断开手机 VPN。
class VpnPage extends StatefulWidget {
  const VpnPage({super.key});

  @override
  State<VpnPage> createState() => _VpnPageState();
}

class _VpnPageState extends State<VpnPage> {
  final _vpnService = VpnServiceImpl();
  final _serverController = TextEditingController(text: '23.94.207.26');
  final _portController = TextEditingController(text: '500');
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _vpnService.load().catchError((e) {
      print('VPN load error: $e');
    });
    _vpnService.onVpnPermissionGranted(() {
      // VPN 权限已开通（包括系统设置里手动开启 VPN）
      setState(() {
        // 可在此处添加权限开通后的业务逻辑，例如弹窗提示、记录日志等
      });
    });
  }

  @override
  void dispose() {
    _serverController.dispose();
    _portController.dispose();
    super.dispose();
  }

  Future<void> _toggleVpn() async {
    setState(() => _errorText = null);

    if (_vpnService.isConnected) {
      await _vpnService.disconnect();
      return;
    }

    final port = int.tryParse(_portController.text.trim());
    final server = _serverController.text.trim();

    if (server.isEmpty) {
      setState(() => _errorText = '请输入服务器地址');
      return;
    }
    if (port == null || port <= 0 || port > 65535) {
      setState(() => _errorText = '请输入有效的端口号（1-65535）');
      return;
    }

    // 检查 VPN 权限是否已开通
    final hasPermission = await _vpnService.checkVpnPermission();

    if (!hasPermission) {
      // 尚未配置：先在 App 中保存 VPN 配置到系统偏好设置，
      // 这样 iPhone 系统设置 > VPN 才会出现该 App 的 VPN 绑定条目
      try {
        await _vpnService.configure(server, port);
      } catch (e) {
        setState(() => _errorText = '配置保存失败：$e');
        return;
      }

      // 配置已保存，打开系统设置引导用户开启 VPN
      await _vpnService.openVPNSettings();
      setState(() => _errorText = 'VPN 配置已保存，请在系统设置 > VPN 中开启该配置，返回后重新连接');
      return;
    }

    // 已有权限，直接连接
    try {
      await _vpnService.connect();
    } catch (e) {
      setState(() => _errorText = '连接失败：$e');
    }
  }

  Color _statusColor(VpnStatus status) {
    switch (status) {
      case VpnStatus.connected:
        return Colors.green;
      case VpnStatus.connecting:
      case VpnStatus.disconnecting:
        return Colors.orange;
      case VpnStatus.invalid:
      case VpnStatus.unknown:
        return Colors.red;
      case VpnStatus.disconnected:
        return Colors.grey;
    }
  }

  IconData _statusIcon(VpnStatus status) {
    switch (status) {
      case VpnStatus.connected:
        return Icons.vpn_lock;
      case VpnStatus.connecting:
      case VpnStatus.disconnecting:
        return Icons.hourglass_empty;
      case VpnStatus.invalid:
      case VpnStatus.unknown:
        return Icons.error;
      case VpnStatus.disconnected:
        return Icons.lock_open;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('VPN'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsPage()),
              );
            },
            tooltip: '设置',
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 24),

            // 状态卡片
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(
                      _statusIcon(_vpnService.status),
                      size: 48,
                      color: _statusColor(_vpnService.status),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _vpnService.statusText,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: _statusColor(_vpnService.status),
                      ),
                    ),
                    if (_vpnService.isConnected) ...[
                      const SizedBox(height: 8),
                      Text(
                        '服务器：${_serverController.text.trim()}:${_portController.text.trim()}',
                        style: const TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // 服务器配置
            TextField(
              controller: _serverController,
              decoration: const InputDecoration(
                labelText: '服务器地址',
                hintText: '例如：23.94.207.26',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.web),
              ),
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _portController,
                    decoration: const InputDecoration(
                      labelText: '端口',
                      hintText: '500',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.numbers),
                    ),
                    keyboardType: TextInputType.number,
                  ),
                ),
              ],
            ),

            if (_errorText != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorText!,
                style: const TextStyle(color: Colors.red, fontSize: 14),
              ),
            ],

            const Spacer(),

            // 连接按钮
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _vpnService.isConnecting ? null : _toggleVpn,
                icon: Icon(
                  Icons.power_settings_new,
                  color: _vpnService.isConnected ? Colors.red : Colors.blue,
                ),
                label: Text(
                  _vpnService.isConnecting
                      ? (_vpnService.isConnected ? '正在断开...' : '连接中...')
                      : (_vpnService.isConnected ? '断开 VPN' : '连接 VPN'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _vpnService.isConnected
                      ? Colors.red
                      : Colors.blue,
                  foregroundColor: Colors.white,
                ),
              ),
            ),

            // VPN 绑定入口
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _vpnService.isConnecting ? null : () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const VpnBindingPage()),
                  );
                },
                icon: const Icon(Icons.link),
                label: const Text('VPN 绑定'),
              ),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}