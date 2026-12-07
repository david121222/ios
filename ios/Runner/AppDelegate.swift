import Flutter
import UIKit
import NetworkExtension

@main
@objc class AppDelegate: FlutterAppDelegate {

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {

        let controller = window?.rootViewController as! FlutterViewController
        let vpnChannel = FlutterMethodChannel(
            name: "com.vpn.ios/vpn",
            binaryMessenger: controller.binaryMessenger
        )
        let vpnHandler = VpnChannelHandler()
        vpnHandler.setup(channel: vpnChannel)

        // App 启动时自动加载已保存的 VPN 配置
        vpnHandler.loadOnLaunch()

        return super.application(
            application,
            didFinishLaunchingWithOptions: launchOptions
        )
    }
}
