import Flutter
import UIKit
import NetworkExtension

@main
@objc class AppDelegate: FlutterAppDelegate {

    // MARK: - VPN 通道处理器

    private var vpnHandler: VpnChannelHandler?

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {

        guard let controller = window?.rootViewController as? FlutterViewController else {
            return super.application(application, didFinishLaunchingWithOptions: launchOptions)
        }

        // 创建 VPN 平台通道处理器（与 Flutter 端 com.vpn.ios/vpn 对应）
        vpnHandler = VpnChannelHandler(messenger: controller.binaryMessenger)

        // App 启动时自动加载已保存的 VPN 配置
        vpnHandler?.loadVpnOnLaunch()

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
            vpnHandler?.configureAndSaveVpn(server: server, port: port)
            return true

        case "/connect":
            vpnHandler?.connectVpn()
            return true

        case "/disconnect":
            vpnHandler?.disconnectVpn()
            return true

        case "/status":
            vpnHandler?.sendStatusChanged()
            return true

        default:
            print("[VPN URL] 未知路径: \(path)")
            return false
        }
    }






}
