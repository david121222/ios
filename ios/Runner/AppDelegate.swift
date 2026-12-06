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
      // 保存配置到系统偏好设置，否则 startVPNTunnel 会报 configurationInvalid
      vpnManager.saveToPreferences { error in
        if let error = error {
          result(FlutterError(
            code: "SAVE_ERROR",
            message: error.localizedDescription,
            details: nil
          ))
        } else {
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
      if let error = error {
        result(FlutterError(
          code: "LOAD_ERROR",
          message: error.localizedDescription,
          details: nil
        ))
      } else {
        result(nil)
      }
    }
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