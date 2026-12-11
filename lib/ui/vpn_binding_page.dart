import 'package:flutter/material.dart';
import '../services/vpn_service.dart';

/// VPN 绑定页面：将 VPN 配置保存到 iPhone 系统设置，使其在
/// “设置 > VPN”中出现该 App 的 VPN 绑定条目，并可跳转系统设置开启。
class VpnBindingPage extends StatefulWidget {
  const VpnBindingPage({super.key});

  @override
  State<VpnBindingPage> createState() => _VpnBindingPageState();
}

class _VpnBindingPageState extends State<VpnBindingPage> {
  final _vpnService = VpnServiceImpl();
  final _serverController = TextEditingController(text: '23.94.207.26');
  final _portController = TextEditingController(text: '500');
  String? _message;
  bool _isSaving = false;

  @override
  void dispose() {
    _serverController.dispose();
    _portController.dispose();
    super.dispose();
  }

  Future<void> _bindToSystemSettings() async {
    setState(() {
      _message = null;
      _isSaving = true;
    });

    final port = int.tryParse(_portController.text.trim());
    final server = _serverController.text.trim();

    if (server.isEmpty) {
      setState(() {
        _message = '请输入服务器地址';
        _isSaving = false;
      });
      return;
    }
    if (port == null || port <= 0 || port > 65535) {
      setState(() {
        _message = '请输入有效的端口号（1-65535）';
        _isSaving = false;
      });
      return;
    }

    try {
      await _vpnService.configure(server, port);
      if (mounted) {
        setState(() {
          _message = 'VPN 已绑定到系统设置。请前往 iPhone“设置 > VPN”开启该配置。';
          _isSaving = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _message = '绑定失败：$e';
          _isSaving = false;
        });
      }
    }
  }

  Future<void> _openSystemSettings() async {
    try {
      await _vpnService.openVPNSettings();
    } catch (e) {
      if (mounted) {
        setState(() {
          _message = '打开系统设置失败：$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('VPN 绑定'),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'VPN 绑定',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              '保存后，该 VPN 配置将出现在 iPhone 系统“设置 > VPN”中，\n你可以在那里手动开启/关闭 VPN。',
              style: TextStyle(fontSize: 14, color: Colors.grey),
            ),
            const SizedBox(height: 24),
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
            TextField(
              controller: _portController,
              decoration: const InputDecoration(
                labelText: '端口',
                hintText: '500',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.numbers),
              ),
              keyboardType: TextInputType.number,
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: const TextStyle(color: Colors.red, fontSize: 14),
              ),
            ],
            const Spacer(),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _bindToSystemSettings,
                icon: const Icon(Icons.link),
                label: Text(
                  _isSaving ? '绑定中...' : '保存到系统设置（绑定 VPN）',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _openSystemSettings,
                icon: const Icon(Icons.settings),
                label: const Text('打开系统 VPN 设置'),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}
