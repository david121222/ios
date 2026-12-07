
import Flutter
import UIKit
import NetworkExtension

// MARK: - AppDelegate

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    // 注册 VPN 平台通道
    guard let registrar = registrar(forPlugin: "VpnChannelHandler") else {
      return false
    }

    VpnChannelHandler.register(with: registrar)

    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

  func didInitializeImplicitFlutterEngine(
    _ engineBridge: FlutterImplicitEngineBridge
  ) {
    GeneratedPluginRegistrant.register(
      with: engineBridge.pluginRegistry
    )
  }
}

// MARK: - VPN Channel Handler

class VpnChannelHandler: NSObject, FlutterPlugin {

  // 必须与 Xcode 中 PacketTunnelExtension Target 的 Bundle Identifier 一致
  private let providerBundleIdentifier = "com.mpx.vpn"

  private let vpnDescription = "VPN Client"

  // 当前实例使用的 Packet Tunnel Manager
  private var vpnManager: NETunnelProviderManager?

  // Flutter MethodChannel
  private static var channel: FlutterMethodChannel?

  // 当前正在使用的 VPN Manager
  private static var currentManager: NETunnelProviderManager?

  // VPN 状态监听器，避免重复注册
  private static var statusObserver: NSObjectProtocol?

  // MARK: - Register

  static func register(with registrar: FlutterPluginRegistrar) {

    let channel = FlutterMethodChannel(
      name: "com.vpn.ios/vpn",
      binaryMessenger: registrar.messenger()
    )

    let instance = VpnChannelHandler()

    self.channel = channel

    registrar.addMethodCallDelegate(
      instance,
      channel: channel
    )

    // 加载已经保存的 Packet Tunnel 配置
    instance.loadManager(createIfNeeded: false) { result in

      switch result {

      case .success(let manager):

        instance.vpnManager = manager

        Self.currentManager = manager

        Self.registerStatusObserver(manager: manager)

        Self.sendStatusChanged()

      case .failure:

        // 首次安装时可能还没有 VPN 配置，这是正常情况
        break
      }
    }
  }

  // MARK: - VPN Manager Loading

  /// 从系统偏好设置中加载 Packet Tunnel Manager。
  ///
  /// createIfNeeded:
  /// true  - 找不到现有配置时创建新的 Manager
  /// false - 找不到现有配置时返回错误
  private func loadManager(
    createIfNeeded: Bool,
    completion: @escaping (Result<NETunnelProviderManager, Error>) -> Void
  ) {

    NETunnelProviderManager.loadAllFromPreferences { managers, error in

      if let error = error {
        completion(.failure(error))
        return
      }

      // 查找当前 App 对应的 Packet Tunnel 配置
      let existingManager = (managers ?? []).first { manager in

        guard let proto = manager.protocolConfiguration
          as? NETunnelProviderProtocol else {
          return false
        }

        return proto.providerBundleIdentifier
          == self.providerBundleIdentifier
      }

      if let manager = existingManager {

        self.vpnManager = manager

        Self.currentManager = manager

        completion(.success(manager))

        return
      }

      // 不存在配置
      guard createIfNeeded else {

        let error = NSError(
          domain: "VpnChannelHandler",
          code: 1001,
          userInfo: [
            NSLocalizedDescriptionKey: "尚未配置 VPN"
          ]
        )

        completion(.failure(error))

        return
      }

      // 创建新的 Packet Tunnel Manager
      let manager = NETunnelProviderManager()

      self.vpnManager = manager

      Self.currentManager = manager

      completion(.success(manager))
    }
  }

  // MARK: - VPN Status Observer

  private static func registerStatusObserver(
    manager: NETunnelProviderManager
  ) {

    // 移除旧监听器
    if let observer = statusObserver {
      NotificationCenter.default.removeObserver(observer)
      statusObserver = nil
    }

    // 监听 VPN 连接状态变化
    statusObserver = NotificationCenter.default.addObserver(
      forName: .NEVPNStatusDidChange,
      object: manager.connection,
      queue: .main
    ) { _ in

      Self.sendStatusChanged()
    }
  }

  /// 向 Flutter 推送 VPN 状态
  static func sendStatusChanged() {

    guard let channel = channel else {
      return
    }

    guard let manager = currentManager else {
      return
    }

    let status = manager.connection.status.rawValue

    channel.invokeMethod(
      "onStatusChanged",
      arguments: String(status)
    )

    // NEVPNStatus.connected = 3
    if status == NEVPNStatus.connected.rawValue {

      UserDefaults.standard.set(
        true,
        forKey: "vpn_permission_granted"
      )

      channel.invokeMethod(
        "onVpnPermissionGranted",
        arguments: nil
      )
    }
  }

  // MARK: - Permission

  /// 查询 VPN 配置授权状态
  static func checkVpnPermission() -> Bool {

    return UserDefaults.standard.bool(
      forKey: "vpn_permission_granted"
    )
  }

  // MARK: - Open VPN Settings

  /// 打开系统设置
  static func openVPNSettings() {

    if let url = URL(string: "App-prefs:General"),
       UIApplication.shared.canOpenURL(url) {

      UIApplication.shared.open(
        url,
        options: [:],
        completionHandler: nil
      )

      return
    }

    if let url = URL(string: UIApplication.openSettingsURLString) {

      UIApplication.shared.open(
        url,
        options: [:],
        completionHandler: nil
      )
    }
  }

  // MARK: - Flutter Method Handler

  func handle(
    _ call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {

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
      result(Self.checkVpnPermission())

    case "openVPNSettings":
      Self.openVPNSettings()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - Configure VPN

  private func handleConfigure(
    call: FlutterMethodCall,
    result: @escaping FlutterResult
  ) {

    guard let args = call.arguments as? [String: Any],
          let server = args["server"] as? String,
          let port = args["port"] as? Int,
          !server.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
          (1...65535).contains(port) else {

      result(
        FlutterError(
          code: "INVALID_ARGS",
          message: "服务器地址或端口无效",
          details: nil
        )
      )

      return
    }

    // 先从系统加载现有配置，再创建或更新
    loadManager(createIfNeeded: true) { loadResult in

      switch loadResult {

      case .failure(let error):

        result(
          FlutterError(
            code: "LOAD_ERROR",
            message: "加载 VPN 配置失败：\(error.localizedDescription)",
            details: nil
          )
        )

      case .success(let manager):

        // 创建 Packet Tunnel 协议
        let proto = NETunnelProviderProtocol()

        proto.providerBundleIdentifier =
          self.providerBundleIdentifier

        proto.serverAddress = server

        proto.providerConfiguration = [
          "server": server,
          "port": port
        ]

        // 设置 VPN 配置
        manager.protocolConfiguration = proto

        manager.localizedDescription = self.vpnDescription

        manager.isEnabled = true

        // 保存到 iOS 系统 VPN 偏好设置
        manager.saveToPreferences { error in

          if let error = error {

            result(
              FlutterError(
                code: "SAVE_ERROR",
                message: "保存 VPN 配置失败：\(error.localizedDescription)",
                details: nil
              )
            )

            return
          }

          // 保存后重新加载，确保使用系统持久化后的配置
          manager.loadFromPreferences { reloadError in

            if let reloadError = reloadError {

              result(
                FlutterError(
                  code: "RELOAD_ERROR",
                  message: "VPN 配置保存成功，但重新加载失败：\(reloadError.localizedDescription)",
                  details: nil
                )
              )

              return
            }

            self.vpnManager = manager

            Self.currentManager = manager

            Self.registerStatusObserver(manager: manager)

            // saveToPreferences 成功表示系统接受了配置保存请求
            UserDefaults.standard.set(
              true,
              forKey: "vpn_permission_granted"
            )

            Self.sendStatusChanged()

            result(nil)
          }
        }
      }
    }
  }

  // MARK: - Connect VPN

  private func handleConnect(
    result: @escaping FlutterResult
  ) {

    loadManager(createIfNeeded: false) { loadResult in

      switch loadResult {

      case .failure:

        result(
          FlutterError(
            code: "NOT_CONFIGURED",
            message: "未配置 VPN，请先调用 configure",
            details: nil
          )
        )

      case .success(let manager):

        guard manager.protocolConfiguration
          is NETunnelProviderProtocol else {

          result(
            FlutterError(
              code: "INVALID_PROTOCOL",
              message: "VPN 协议配置无效，请重新配置",
              details: nil
            )
          )

          return
        }

        guard manager.isEnabled else {

          result(
            FlutterError(
              code: "VPN_DISABLED",
              message: "VPN 配置未启用",
              details: nil
            )
          )

          return
        }

        do {

          try manager.connection.startVPNTunnel()

          self.vpnManager = manager

          Self.currentManager = manager

          Self.registerStatusObserver(manager: manager)

          result(nil)

        } catch {

          result(
            FlutterError(
              code: "CONNECT_ERROR",
              message: "启动 VPN 失败：\(error.localizedDescription)",
              details: nil
            )
          )
        }
      }
    }
  }

  // MARK: - Disconnect VPN

  private func handleDisconnect(
    result: @escaping FlutterResult
  ) {

    loadManager(createIfNeeded: false) { loadResult in

      switch loadResult {

      case .failure:

        result(nil)

      case .success(let manager):

        manager.connection.stopVPNTunnel()

        self.vpnManager = manager

        Self.currentManager = manager

        result(nil)
      }
    }
  }

  // MARK: - Load VPN

  private func handleLoad(
    result: @escaping FlutterResult
  ) {

    loadManager(createIfNeeded: false) { loadResult in

      switch loadResult {

      case .failure(let error):

        result(
          FlutterError(
            code: "LOAD_ERROR",
            message: error.localizedDescription,
            details: nil
          )
        )

      case .success(let manager):

        manager.loadFromPreferences { error in

          if let error = error {

            result(
              FlutterError(
                code: "LOAD_ERROR",
                message: error.localizedDescription,
                details: nil
              )
            )

            return
          }

          self.vpnManager = manager

          Self.currentManager = manager

          Self.registerStatusObserver(manager: manager)

          if manager.protocolConfiguration != nil {

            UserDefaults.standard.set(
              true,
              forKey: "vpn_permission_granted"
            )
          }

          Self.sendStatusChanged()

          result(nil)
        }
      }
    }
  }

  // MARK: - VPN Status

  private func handleStatus(
    result: @escaping FlutterResult
  ) {

    loadManager(createIfNeeded: false) { loadResult in

      switch loadResult {

      case .failure:

        // 未配置时返回 disconnected
        result(String(NEVPNStatus.disconnected.rawValue))

      case .success(let manager):

        let status = manager.connection.status.rawValue

        self.vpnManager = manager

        Self.currentManager = manager

        result(String(status))
      }
    }
  }
}
