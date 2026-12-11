import Flutter
import UIKit
import NetworkExtension

// MARK: - VpnChannelHandler
/// VPN platform channel handler inline to avoid cross-file Target Membership issues.
/// Handles Flutter method calls on channel "com.vpn.ios/vpn" to prevent MissingPluginException.
public class VpnChannelHandler: NSObject {
  public static let channelName = "com.vpn.ios/vpn"

  private var channel: FlutterMethodChannel?
  private let vpnManager = NEVPNManager.shared()

  /// Initializes and registers the MethodChannel handler.
  /// - Parameter messenger: Flutter binary messenger from AppDelegate or FlutterImplicitEngineDelegate.
  public init(messenger: FlutterBinaryMessenger) {
    super.init()
    self.channel = FlutterMethodChannel(name: Self.channelName, binaryMessenger: messenger)
    self.channel?.setMethodCallHandler(handleMethodCall)
  }

  /// Sends current VPN status to Flutter.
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

  /// Loads saved VPN config on launch.
  public func loadVpnOnLaunch() {
    vpnManager.loadFromPreferences { _ in
      if self.vpnManager.protocolConfiguration != nil {
        UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
        UserDefaults.standard.synchronize()
        self.sendStatusChanged()
      }
    }
  }

  /// Configures and saves VPN (called from URL Scheme / Universal Links).
  public func configureAndSaveVpn(server: String, port: Int) {
    do {
      try configureVpn(server: server, port: port)
      vpnManager.saveToPreferences { [weak self] error in
        if let error = error {
          print("[VPN URL] Failed to save config: \(error.localizedDescription)")
        } else {
          UserDefaults.standard.set(true, forKey: "vpn_permission_granted")
          UserDefaults.standard.synchronize()
          self?.sendStatusChanged()
        }
      }
    } catch {
      print("[VPN URL] Failed to configure: \(error.localizedDescription)")
    }
  }

  /// Initiates VPN connection (URL Scheme / Universal Links).
  public func connectVpn() {
    do {
      try vpnManager.connection.startVPNTunnel()
    } catch {
      print("[VPN URL] Failed to connect: \(error.localizedDescription)")
    }
  }

  /// Disconnects VPN connection (URL Scheme / Universal Links).
  public func disconnectVpn() {
    vpnManager.connection.stopVPNTunnel()
  }

  // MARK: - MethodChannel call handling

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

  // MARK: - Public static methods

  /// Checks if VPN permission was granted.
  /// - Returns: true if permission granted in UserDefaults.
  public static func checkVpnPermission() -> Bool {
    return UserDefaults.standard.bool(forKey: "vpn_permission_granted")
  }

  /// Opens VPN settings URL.
  /// - Returns: true if URL was opened successfully.
  public static func openVPNSettings() -> Bool {
    if let url = URL(string: "App-prefs:General"),
       UIApplication.shared.canOpenURL(url) {
      UIApplication.shared.open(url, options: [:], completionHandler: nil)
      return true
    }
    if let url = URL(string: UIApplication.openSettingsURLString) {
      UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }
    return false
  }

  // MARK: - Private methods

  private func handleConfigure(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let server = args["server"] as? String,
          let port = args["port"] as? Int else {
      result(FlutterError(
        code: "INVALID_ARGS",
        message: "Invalid server address or port",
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
            message: "Failed to save VPN config: \(error.localizedDescription)",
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
        // First use has no saved config; loadFromPreferences may error, this is normal.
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

  /// Configures personal VPN using standard IKEv2 protocol, no Packet Tunnel Extension required.
    private func configureVpn(server: String, port: Int) throws {
          let proto = NEVPNProtocolIKEv2()

          // 1. 基础服务器配置
          proto.serverAddress = server
          // ⚠️ 关键修改：Remote ID 必须和服务端配置一致，通常是用户名或特定域名，不要填 IP
          proto.remoteIdentifier = "vpnuser"
          proto.localIdentifier = ""

          // 2. 认证方式：账号密码（EAP）
          proto.authenticationMethod = .none
          proto.useExtendedAuthentication = true // 必须为 true，开启 EAP 认证
          proto.username = "vpnuser"

          // 3. 密码存入 Keychain
          // ⚠️ 实际开发中，密码应当由 Flutter 通过 MethodChannel 传过来，这里先写死用于测试
          let password = "NpbT8khMAMPL7EyR"
          let passwordData = password.data(using: .utf8)!
          let passwordKeychainID = "vpn_password_secret"

          let queryDelete: [String: Any] = [
              kSecClass as String: kSecClassGenericPassword,
              kSecAttrAccount as String: passwordKeychainID
          ]
          SecItemDelete(queryDelete as CFDictionary)

          let queryAdd: [String: Any] = [
              kSecClass as String: kSecClassGenericPassword,
              kSecAttrAccount as String: passwordKeychainID,
              kSecValueData as String: passwordData,
              kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
          ]
          let status = SecItemAdd(queryAdd as CFDictionary, nil)
          guard status == errSecSuccess else {
              throw NSError(domain: "VPN", code: Int(status), userInfo: [NSLocalizedDescriptionKey: "无法写入密码"])
          }

          let queryGet: [String: Any] = [
              kSecClass as String: kSecClassGenericPassword,
              kSecAttrAccount as String: passwordKeychainID,
              kSecReturnPersistentRef as String: true,
              kSecMatchLimit as String: kSecMatchLimitOne
          ]
          var result: AnyObject?
          let getStatus = SecItemCopyMatching(queryGet as CFDictionary, &result)

          if getStatus == errSecSuccess, let persistentRef = result {
              proto.passwordReference = persistentRef as? Data
          } else {
              throw NSError(domain: "VPN", code: Int(getStatus), userInfo: [NSLocalizedDescriptionKey: "无法读取密码引用"])
          }

          // 4. 其他配置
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
    // VPN channel initialized in didInitializeImplicitFlutterEngine to avoid MissingPluginException
    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

   func didInitializeImplicitFlutterEngine(
     _ engineBridge: FlutterImplicitEngineBridge
   ) {
     // Initialize VPN platform channel handler (com.vpn.ios/vpn)
     vpnHandler = VpnChannelHandler(messenger: engineBridge.applicationRegistrar.messenger())
     vpnHandler?.loadVpnOnLaunch()

     GeneratedPluginRegistrant.register(
       with: engineBridge.pluginRegistry
     )
   }

  // MARK: - Custom URL Scheme handling (vpn://...)

  /// Handles custom URL Scheme invocation of App (e.g.: vpn://configure?server=xxx&port=500)
  override func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
          let scheme = components.scheme?.lowercased(),
          scheme == "vpn" else {
      return super.application(app, open: url, options: options)
    }

    return handleVpnUrl(url: url)
  }

  /// Handles Universal Links (https://yourdomain.com/vpn/configure?server=xxx&port=500)
  override func application(_ application: UIApplication, continue userActivity: NSUserActivity, restorationHandler: @escaping ([any UIUserActivityRestoring]?) -> Void) -> Bool {
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
       let incomingURL = userActivity.webpageURL {
      return handleVpnUrl(url: incomingURL)
    }
    return super.application(application, continue: userActivity, restorationHandler: restorationHandler)
  }

  /// Parses VPN link and executes the corresponding operation.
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
        print("[VPN URL] Missing server or port parameters")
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
      print("[VPN URL] Unknown path: \(path)")
      return false
    }
  }
}
