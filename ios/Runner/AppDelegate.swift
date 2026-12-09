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

    // MARK: - 自定义 URL Scheme 处理（vpn://...）

    /// 处理自定义 URL Scheme 调起 App（例如：vpn://configure?server=xxx&port=443）
    override func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              scheme == "vpn" else {
            return super.application(app, open: url, options: options)
        }

        return handleVpnUrl(url: url)
    }

    /// 处理 Universal Links（https://yourdomain.com/vpn/configure?server=xxx&port=443）
    override func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([any UIUserActivityRestoring]?) -> Void) -> Bool {
        if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
           let incomingURL = userActivity.webpageURL {
            return handleVpnUrl(url: incomingURL)
        }
        return super.application(application, continue: userActivity, restorationHandler: restorationHandler)
    }

    /// 解析 VPN 链接并执行相应操作
    private func handleVpnUrl(url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }

        let path = components.path.lowercased()
        let queryItems = components.queryItems ?? []

        var server: String?
        var port: Int?
        for item in queryItems {
            if item.name.lowercased() == "server" {
                server = item.value
            } else if item.name.lowercased() == "port" {
                port = Int(item.value ?? "")
            }
        }

        switch path {
        case "/configure", "/config":
            guard let server = server, let port = port else {
                print("[VPN URL] 缺少 server 或 port 参数")
                return false
            }
            configureAndSaveVpn(server: server, port: port)
            return true

        case "/connect":
            connectVpn()
            return true

        case "/disconnect":
            disconnectVpn()
            return true

        case "/status":
            sendStatusChanged()
            return true

        default:
            print("[VPN URL] 未知路径: \(path)")
            return false
        }
    }

    /// 配置并保存 VPN（供链接调用）
    private func configureAndSaveVpn(server: String, port: Int) {
        do {
            try configureVpn(server: server, port: port)
            vpnManager.saveToPreferences { [weak self] error in
                if let error = error {
                    print("[VPN URL] 保存配置失败: \(error.localizedDescription)")
                } else {
                    UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
                    UserDefaults.standard.synchronize()
                    self?.sendStatusChanged()
                }
            }
        } catch {
            print("[VPN URL] 配置失败: \(error.localizedDescription)")
        }
    }

    /// 发起 VPN 连接（供链接调用）
    private func connectVpn() {
        do {
            try vpnManager.connection.startVPNTunnel()
        } catch {
            print("[VPN URL] 连接失败: \(error.localizedDescription)")
        }
    }

    /// 断开 VPN 连接（供链接调用）
    private func disconnectVpn() {
        vpnManager.connection.stopVPNTunnel()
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
            try vpnManager.connection.startVPNTunnel()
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
        vpnManager.connection.stopVPNTunnel()
        result(nil)
    }

    private func handleLoad(result: @escaping FlutterResult) {
        vpnManager.loadFromPreferences { error in
            if error != nil {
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
