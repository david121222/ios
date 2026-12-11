
import Foundation
import Network
import NetworkExtension
import Darwin

/// Packet Tunnel Provider
///
/// 数据帧协议：
/// 4 字节 UInt32 大端长度 + 原始 IP 包
final class PacketTunnelProvider: NEPacketTunnelProvider {

    private var connection: NWConnection?
    private var receiveBuffer = Data()

    private let queue = DispatchQueue(
        label: "com.mpx.vpn.packet-tunnel"
    )

    private var isStopping = false

    // MARK: - Start Tunnel

    override func startTunnel(
        options: [String: NSObject]?,
        completionHandler: @escaping (Error?) -> Void
    ) {

        guard let proto = protocolConfiguration
                as? NETunnelProviderProtocol else {

            completionHandler(makeError(
                code: 1001,
                message: "VPN 协议配置无效"
            ))
            return
        }

        guard let server = proto.serverAddress,
              !server.isEmpty else {

            completionHandler(makeError(
                code: 1002,
                message: "VPN 服务器地址为空"
            ))
            return
        }

        let providerConfig = proto.providerConfiguration ?? [:]

        let port = providerConfig["port"] as? Int ?? 500

        guard (1...65535).contains(port) else {

            completionHandler(makeError(
                code: 1003,
                message: "VPN 服务器端口无效"
            ))
            return
        }

        isStopping = false
        receiveBuffer.removeAll()

        NSLog("[VPN] 开始连接服务器：%@:%d", server, port)

        // 先建立底层 TLS 连接，再设置默认路由，
        // 避免连接服务器的流量被新建的 VPN 默认路由再次送入隧道。
        connectToServer(
            host: server,
            port: port
        ) { [weak self] error in

            guard let self = self else {
                completionHandler(
                    NSError(
                        domain: "PacketTunnelProvider",
                        code: 1004,
                        userInfo: [
                            NSLocalizedDescriptionKey: "VPN Provider 已释放"
                        ]
                    )
                )
                return
            }

            if let error = error {
                completionHandler(error)
                return
            }

            self.configureNetworkSettings { settingsError in

                if let settingsError = settingsError {
                    self.connection?.cancel()
                    self.connection = nil
                    completionHandler(settingsError)
                    return
                }

                self.startReadingPackets()

                completionHandler(nil)

                NSLog("[VPN] 隧道启动成功")
            }
        }
    }

    // MARK: - Stop Tunnel

    override func stopTunnel(
        with reason: NEProviderStopReason,
        completionHandler: @escaping () -> Void
    ) {

        isStopping = true

        connection?.cancel()
        connection = nil

        receiveBuffer.removeAll()

        NSLog("[VPN] 隧道已停止，reason=%ld", reason.rawValue)

        completionHandler()
    }

    // MARK: - Network Settings

    private func configureNetworkSettings(
        completion: @escaping (Error?) -> Void
    ) {

        let settings = NEPacketTunnelNetworkSettings(
            tunnelRemoteAddress: "10.0.0.2"
        )

        settings.ipv4Settings = NEIPv4Settings(
            addresses: ["10.0.0.2"],
            subnetMasks: ["255.255.255.0"]
        )

        settings.ipv4Settings?.includedRoutes = [
            NEIPv4Route(
                destinationAddress: "0.0.0.0",
                subnetMask: "0.0.0.0"
            )
        ]

        settings.dnsSettings = NEDNSSettings(
            servers: ["8.8.8.8"]
        )

        settings.mtu = 1400

        setTunnelNetworkSettings(settings) { error in

            if let error = error {
                NSLog(
                    "[VPN] 设置虚拟网卡失败：%@",
                    error.localizedDescription
                )
            }

            completion(error)
        }
    }

    // MARK: - TLS Connection

    private func connectToServer(
        host: String,
        port: Int,
        completion: @escaping (Error?) -> Void
    ) {

        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {

            completion(makeError(
                code: 1005,
                message: "无效的服务器端口"
            ))
            return
        }

        let endpoint = NWEndpoint.hostPort(
            host: NWEndpoint.Host(host),
            port: nwPort
        )

        let conn = NWConnection(
            to: endpoint,
            using: .tls
        )

        connection = conn

        conn.stateUpdateHandler = { [weak self] state in

            guard let self = self else {
                return
            }

            switch state {

            case .ready:

                NSLog("[VPN] TLS 连接成功")

                self.receiveFromServer()

                completion(nil)

            case .failed(let error):

                NSLog(
                    "[VPN] TLS 连接失败：%@",
                    error.localizedDescription
                )

                self.connection = nil

                completion(error)

            case .cancelled:

                NSLog("[VPN] TLS 连接已取消")

            default:
                break
            }
        }

        conn.start(queue: queue)
    }

    // MARK: - Read Packets From iOS

    private func startReadingPackets() {

        guard !isStopping else {
            return
        }

        packetFlow.readPackets { [weak self] packets, protocols in

            guard let self = self,
                  !self.isStopping else {
                return
            }

            for packet in packets {
                self.sendPacketToServer(packet)
            }

            self.startReadingPackets()
        }
    }

    // MARK: - Send Packet To Server

    private func sendPacketToServer(_ packet: Data) {

        guard !isStopping,
              let connection = connection else {
            return
        }

        guard !packet.isEmpty,
              packet.count <= 65535 else {
            return
        }

        var frame = Data()

        var length = UInt32(packet.count).bigEndian

        frame.append(
            Data(bytes: &length, count: 4)
        )

        frame.append(packet)

        connection.send(
            content: frame,
            completion: .contentProcessed { error in

                if let error = error {

                    NSLog(
                        "[VPN] 发送数据失败：%@",
                        error.localizedDescription
                    )
                }
            }
        )
    }

    // MARK: - Receive Data From Server

    private func receiveFromServer() {

        guard !isStopping,
              let connection = connection else {
            return
        }

        connection.receive(
            minimumIncompleteLength: 1,
            maximumLength: 65536
        ) { [weak self] content, _, isComplete, error in

            guard let self = self,
                  !self.isStopping else {
                return
            }

            if let error = error {

                NSLog(
                    "[VPN] 接收服务器数据失败：%@",
                    error.localizedDescription
                )

                return
            }

            if let content = content,
               !content.isEmpty {

                self.receiveBuffer.append(content)

                self.parseReceivedFrames()
            }

            if isComplete {

                NSLog("[VPN] 服务器关闭连接")

                return
            }

            self.receiveFromServer()
        }
    }

    // MARK: - Parse TCP Frames

    /// TCP 是字节流，不能假定一次 receive 就对应一个完整数据帧。
    /// 缓冲区可能包含半个帧，也可能包含多个完整帧。
    private func parseReceivedFrames() {

        while receiveBuffer.count >= 4 {

            let b0 = UInt32(receiveBuffer[0])
            let b1 = UInt32(receiveBuffer[1])
            let b2 = UInt32(receiveBuffer[2])
            let b3 = UInt32(receiveBuffer[3])

            let length =
                (b0 << 24) |
                (b1 << 16) |
                (b2 << 8) |
                b3

            guard length > 0,
                  length <= 65535 else {

                NSLog("[VPN] 收到非法数据帧长度：%u", length)

                connection?.cancel()
                connection = nil

                return
            }

            let frameLength = 4 + Int(length)

            // 数据还没有收完整，等待下一次 receive
            guard receiveBuffer.count >= frameLength else {
                return
            }

            let packet = receiveBuffer.subdata(
                in: 4..<frameLength
            )

            receiveBuffer.removeSubrange(
                0..<frameLength
            )

            writePacketToTunnel(packet)
        }
    }

    // MARK: - Write Packet To iOS

    private func writePacketToTunnel(_ packet: Data) {

        guard let firstByte = packet.first else {
            return
        }

        let version = firstByte >> 4

        let proto: Int32

        switch version {

        case 4:
            proto = AF_INET

        case 6:
            proto = AF_INET6

        default:
            NSLog("[VPN] 不支持的 IP 协议版本：%d", version)
            return
        }

        let success = packetFlow.writePackets(
            [packet],
            withProtocols: [
                NSNumber(value: proto)
            ]
        )

        if !success {
            NSLog("[VPN] 写入虚拟网卡失败")
        }
    }

    // MARK: - Error

    private func makeError(
        code: Int,
        message: String
    ) -> NSError {

        return NSError(
            domain: "PacketTunnelProvider",
            code: code,
            userInfo: [
                NSLocalizedDescriptionKey: message
            ]
        )
    }
}
