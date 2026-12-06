import 'package:flutter/material.dart';

/// VPN 主页面：iOS 端直接进入此页面，无需登录。
class VpnPage extends StatelessWidget {
  const VpnPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('VPN'),
        centerTitle: true,
      ),
      body: const Center(
        child: Text('VPN Page'),
      ),
    );
  }
}