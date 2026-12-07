import Flutter
import UIKit
import NetworkExtension

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // 注册 VPN 平台通道插件
    guard let registrar = registrar(forPlugin: "VpnChannelHandler") else {
        return false
    }
    VpnChannelHandler.register(with: registrar)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}

/// Flutter 平台通道处理器：与 iOS NEVPNManager 通信，实现 VPN 连接/断开。
class VpnChannelHandler: NSObject, FlutterPlugin {

  private let vpnManager = NEVPNManager.shared()
  private static var channel: FlutterMethodChannel?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.vpn.ios/vpn",
      binaryMessenger: registrar.messenger()
    )
    let instance = VpnChannelHandler()
    self.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)

    // App 启动时自动加载已保存的 VPN 配置，使系统设置 > VPN 中能显示该 App 的 VPN 绑定
    let vpnManager = NEVPNManager.shared()
    vpnManager.loadFromPreferences { _ in
      if vpnManager.protocolConfiguration != nil {
        UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
        UserDefaults.standard.synchronize()
        VpnChannelHandler.sendStatusChanged()
      }
    }

    // 监听 VPN 连接状态变化，实时推送给 Flutter
    NotificationCenter.default.addObserver(
      forName: NSNotification.Name.NEVPNStatusDidChange,
      object: NEVPNManager.shared().connection,
      queue: .main
    ) { _ in
      VpnChannelHandler.sendStatusChanged()
    }
  }

  /// 向 Flutter 发送当前 VPN 状态
  static func sendStatusChanged() {
    guard let channel = channel else { return }
    let vpnManager = NEVPNManager.shared()
    let status = vpnManager.connection.status.rawValue
    channel.invokeMethod("onStatusChanged", arguments: String(status))

    // 当 VPN 已连接（无论是通过 App 连接还是系统设置开启），标记权限已开通
    if status == 3 { // NEVPNStatus.connected.rawValue = 3
      // 保存 VPN 权限开通状态到 UserDefaults
      UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
      UserDefaults.standard.synchronize()
      // 通知 Flutter VPN 权限已开通
      channel.invokeMethod("onVpnPermissionGranted", arguments: nil)
    }
  }

  /// 查询 VPN 权限是否已开通（供 Flutter 调用）
  static func checkVpnPermission() -> Bool {
    return UserDefaults.standard.bool(forKey: "vpn_permission_granted")
  }

  /// 打开 iPhone 系统设置页面（引导用户前往“设置 > VPN”开启 VPN）
  /// iOS 没有公开 API 可直接打开“设置 > VPN”页面，此处打开通用设置
  static func openVPNSettings() {
    // 尝试打开通用设置
    if let url = URL(string: "App-prefs:General"),
       UIApplication.shared.canOpenURL(url) {
      UIApplication.shared.open(url, options: [:], completionHandler: nil)
      return
    }
    // 回退到 App 自身设置页面
    if let url = URL(string: UIApplication.openSettingsURLString) {
      UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "configure":
      handleConfigure(call: call, result: result)
    case "connect":
      handleConnect(result: result)
    case "disconnect":
      handleDisconnect(result: result)
    case "load":
      handleLoad(result: result)
    case "status":
      handleStatus(result: result)
    case "checkVpnPermission":
      result(VpnChannelHandler.checkVpnPermission())
    case "openVPNSettings":
      VpnChannelHandler.openVPNSettings()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - 私有方法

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
      try configure(server: server, port: port)
      // 保存配置到系统偏好设置，保存后才会在 iPhone 系统设置 > VPN 中显示该 App 的 VPN 绑定
      vpnManager.saveToPreferences { error in
        if let error = error {
          result(FlutterError(
            code: "SAVE_ERROR",
            message: "保存 VPN 配置失败：\(error.localizedDescription)",
            details: nil
          ))
        } else {
          // 保存成功后，标记权限已开通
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
    // 检查是否已配置
    guard vpnManager.protocolConfiguration != nil else {
      result(FlutterError(
        code: "NOT_CONFIGURED",
        message: "未配置 VPN，请先调用 configure",
        details: nil
      ))
      return
    }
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
      if let error = error {
        result(FlutterError(
          code: "LOAD_ERROR",
          message: error.localizedDescription,
          details: nil
        ))
      } else {
        // 加载配置成功后，如果已有协议配置，标记权限已开通（系统设置中能看到该 App 的 VPN 绑定）
        if self.vpnManager.protocolConfiguration != nil {
          UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
          UserDefaults.standard.synchronize()
        }
        VpnChannelHandler.sendStatusChanged()
        result(nil)
      }
    }
  }

  private func handleStatus(result: @escaping FlutterResult) {
    let status = vpnManager.connection.status.rawValue
    result(String(status))
  }

  /// 配置个人 VPN（Packet Tunnel Provider）
  private func configure(server: String, port: Int) throws {
    let proto = NETunnelProviderProtocol()
    proto.providerBundleIdentifier = "com.vpn.ios.PacketTunnelExtension"
    proto.serverAddress = server
    proto.providerConfiguration = [
      "server": server,
      "port": port
    ] as [String: Any]

    vpnManager.protocolConfiguration = proto
    vpnManager.localizedDescription = "VPN Client"
    vpnManager.isEnabled = true
  }
}