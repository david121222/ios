import Flutter
import UIKit
import NetworkExtension

// MARK: - AppDelegate

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

    private var vpnHandler: VpnChannelHandler?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {

    // VPN 平台通道由 VpnChannelHandler.swift 在 didInitializeImplicitFlutterEngine 中初始化
    return super.application(
      application,
      didFinishLaunchingWithOptions: launchOptions
    )
  }

  func didInitializeImplicitFlutterEngine(
    _ engineBridge: FlutterImplicitEngineBridge
  ) {
    // 初始化 VPN 平台通道处理器（com.vpn.ios/vpn）
    vpnHandler = VpnChannelHandler(messenger: engineBridge.binaryMessenger)
    vpnHandler?.loadVpnOnLaunch()

    GeneratedPluginRegistrant.register(
      with: engineBridge.pluginRegistry
    )
  }
}