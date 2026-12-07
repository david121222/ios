import Flutter
import UIKit
import NetworkExtension

@main
@objc class AppDelegate: FlutterAppDelegate {

    // MARK: - VPN 通道处理器（内嵌，避免单独文件 Target Membership 问题）

    private var vpnChannel: FlutterMethodChannel?
    private let vpnManager = NEVPNManager.shared()

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {

        guard let controller = window?.rootViewController as? FlutterViewController else {
            return super.application(application, didFinishLaunchingWithOptions: launchOptions)
        }

        // 创建平台通道（与 Flutter 端 com.vpn.ios/vpn 对应）
        vpnChannel = FlutterMethodChannel(
            name: "com.vpn.ios/vpn",
            binaryMessenger: controller.binaryMessenger
        )
        vpnChannel?.setMethodCallHandler(handleMethodCall)

        // App 启动时自动加载已保存的 VPN 配置
        loadVpnOnLaunch()

        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    // MARK: - MethodChannel 调用处理

    private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "configure":
            handleConfigure(call: call, result: result)
        case "connect":
            handleConnect(result: result)
        case "disconnect":
            handleDisconnect(result: result)
        case "load":
            handleLoad(result: result)
        case "checkVpnPermission":
            result(Self.checkVpnPermission())
        case "openVPNSettings":
            Self.openVPNSettings()
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - 公开静态方法

    /// 查询 VPN 权限是否已开通
    static func checkVpnPermission() -> Bool {
        return UserDefaults.standard.bool(forKey: "vpn_permission_granted")
    }

    /// 打开 iPhone 系统设置页面（引导用户前往“设置 > VPN”开启 VPN）
    static func openVPNSettings() {
        if let url = URL(string: "App-prefs:General"),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return
        }
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }

    /// 向 Flutter 发送当前 VPN 状态
    private func sendStatusChanged() {
        guard let channel = vpnChannel else { return }
        let status = vpnManager.connection.status.rawValue
        channel.invokeMethod("onStatusChanged", arguments: String(status))

        if status == 3 { // NEVPNStatus.connected.rawValue = 3
            UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
            UserDefaults.standard.synchronize()
            channel.invokeMethod("onVpnPermissionGranted", arguments: nil)
        }
    }

    // MARK: - 私有方法

    /// App 启动时自动加载已保存的 VPN 配置
    private func loadVpnOnLaunch() {
        vpnManager.loadFromPreferences { _ in
            if self.vpnManager.protocolConfiguration != nil {
                UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
                UserDefaults.standard.synchronize()
                self.sendStatusChanged()
            }
        }
    }

    private func handleConfigure(call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let server = args["server"] as? String,
              let port = args["port"] as? Int else {
            result(FlutterError(
                code: "INVALID_ARGS",
                message: "服务器地址或端口无效",
                details: nil
            ))
            return
        }

        do {
            try configureVpn(server: server, port: port)
            // 保存配置到系统偏好设置，保存后才会在 iPhone 系统设置 > VPN 中显示该 App 的 VPN 绑定
            vpnManager.saveToPreferences { error in
                if let error = error {
                    result(FlutterError(
                        code: "SAVE_ERROR",
                        message: "保存 VPN 配置失败：\(error.localizedDescription)",
                        details: nil
                    ))
                } else {
                    UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
                    UserDefaults.standard.synchronize()
                    result(nil)
                }
            }
        } catch {
            result(FlutterError(
                code: "CONFIG_ERROR",
                message: error.localizedDescription,
                details: nil
            ))
        }
    }

    private func handleConnect(result: @escaping FlutterResult) {
        do {
            try vpnManager.connection.startVPN()
            result(nil)
        } catch {
            result(FlutterError(
                code: "CONNECT_ERROR",
                message: error.localizedDescription,
                details: nil
            ))
        }
    }

    private func handleDisconnect(result: @escaping FlutterResult) {
        vpnManager.connection.stopVPN()
        result(nil)
    }

    private func handleLoad(result: @escaping FlutterResult) {
        vpnManager.loadFromPreferences { error in
            if let error = error {
                // 第一次使用时没有保存的配置，loadFromPreferences 可能会报错，这是正常的，不应中断流程
                result(nil)
            } else {
                if self.vpnManager.protocolConfiguration != nil {
                    UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
                    UserDefaults.standard.synchronize()
                }
                self.sendStatusChanged()
                result(nil)
            }
        }
    }

    /// 配置个人 VPN（使用标准 IKEv2 协议，无需 Packet Tunnel Extension）
    private func configureVpn(server: String, port: Int) throws {
        let proto = NEVPNProtocolIKEv2()
        proto.serverAddress = server
        proto.remoteIdentifier = server
        proto.localIdentifier = server
        proto.authenticationMethod = .none
        proto.useExtendedAuthentication = false
        proto.disconnectOnSleep = false

        vpnManager.protocolConfiguration = proto
        vpnManager.localizedDescription = "VPN Client (\(server))"
        vpnManager.isEnabled = true
    }
}
