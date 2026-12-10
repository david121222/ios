import Flutter
import UIKit
import NetworkExtension

// MARK: - VPN 平台通道处理器（内联，避免跨文件 Target Membership 问题�?

public class VpnChannelHandler: NSObject {

    public static let channelName = "com.vpn.ios/vpn"

    private var channel: FlutterMethodChannel?
    private let vpnManager = NEVPNManager.shared()

    public init(messenger: FlutterBinaryMessenger) {
        super.init()
        self.channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
        self.channel?.setMethodCallHandler(handleMethodCall)
    }
    public func sendStatusChanged() {
        guard let channel = channel else { return }
        let status = vpnManager.connection.status.rawValue
        channel.invokeMethod("onStatusChanged", arguments: String(status))

        if status == 3 { // NEVPNStatus.connected.rawValue = 3
            UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
            UserDefaults.standard.synchronize()
            channel.invokeMethod("onVpnPermissionGranted", arguments: nil)
        }
    }

    public func loadVpnOnLaunch() {
        vpnManager.loadFromPreferences { _ in
            if self.vpnManager.protocolConfiguration != nil {
                UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
                UserDefaults.standard.synchronize()
                self.sendStatusChanged()
            }
        }
    }

    public func configureAndSaveVpn(server: String, port: Int) {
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

    public func connectVpn() {
        do {
            try vpnManager.connection.startVPNTunnel()
        } catch {
            print("[VPN URL] 连接失败: \(error.localizedDescription)")
        }
    }

    public func disconnectVpn() {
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

    // MARK: - 公开静态方�?

    public static func checkVpnPermission() -> Bool {
        return UserDefaults.standard.bool(forKey: "vpn_permission_granted")
    }

    public static func openVPNSettings() {
        if let url = URL(string: "App-prefs:General"),
           UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            return
        }
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }

    // MARK: - 私有方法

    private func handleConfigure(call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let args = call.arguments as? [String: Any],
              let server = args["server"] as? String,
              let port = args["port"] as? Int else {
            result(FlutterError(
                code: "INVALID_ARGS",
                message: "服务器地址或端口无�?,
                details: nil
            ))
            return
        }

        do {
            try configureVpn(server: server, port: port)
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

// MARK: - AppDelegate

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

    private var vpnHandler: VpnChannelHandler?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    // VPN 平台通道�?VpnChannelHandler �?didInitializeImplicitFlutterEngine 中初始化
    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

  func didInitializeImplicitFlutterEngine(
    _ engineBridge: FlutterImplicitEngineBridge
  ) {
    // 初始�?VPN 平台通道处理器（com.vpn.ios/vpn�?
    vpnHandler = VpnChannelHandler(messenger: engineBridge.binaryMessenger)
    vpnHandler?.loadVpnOnLaunch()

    GeneratedPluginRegistrant.register(
      with: engineBridge.pluginRegistry
    )
  }

  // MARK: - 自定�?URL Scheme 处理（vpn://...�?

  /// 处理自定�?URL Scheme 调起 App（例如：vpn://configure?server=xxx&port=443�?
  override func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let scheme = components.scheme?.lowercased(),
          scheme == "vpn" else {
      return super.application(app, open: url, options: options)
    }

    return handleVpnUrl(url: url)
  }

  /// 处理 Universal Links（https://yourdomain.com/vpn/configure?server=xxx&port=443�?
  override func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([any UIUserActivityRestoring]?) -> Void) -> Bool {
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
       let incomingURL = userActivity.webpageURL {
      return handleVpnUrl(url: incomingURL)
    }
    return super.application(application, continue: userActivity, restorationHandler: restorationHandler)
  }

  /// 解析 VPN 链接并执行相应操�?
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
        print("[VPN URL] 缺少 server �?port 参数")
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



