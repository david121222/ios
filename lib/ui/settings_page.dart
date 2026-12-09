import 'package:flutter/material.dart';
import '../services/vpn_service.dart';

/// 设置页面
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        centerTitle: true,
      ),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.info),
            title: const Text('关于'),
            onTap: () {
              showAboutDialog(
                context: context,
                applicationName: 'VPN',
                applicationVersion: '1.0.0+6',
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.vpn_key),
            title: const Text('检查 VPN 权限'),
            subtitle: const Text('查看当前 VPN 配置权限状态'),
            onTap: () async {
              final vpnService = VpnServiceImpl();
              final hasPermission = await vpnService.checkVpnPermission();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('VPN 权限：${hasPermission ? '已开通' : '未开通'}'),
                  ),
                );
              }
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('打开系统设置'),
            subtitle: const Text('前往 iPhone 系统设置页'),
            onTap: () async {
              final vpnService = VpnServiceImpl();
              await vpnService.openVPNSettings();
            },
          ),
        ],
      ),
    );
  }
}
