import Cocoa
import FlutterMacOS
import NetworkExtension

class MainFlutterWindow: NSWindow {
  private static let softEtherChannel = "app.bulbvpn.com/softether"
  private static let providerBundle = "app.bulbvpn.com.VPNExtension"

  private var softEtherChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // The Dart SoftEther client talks over this channel. Android implements
    // it in MainActivity.kt; macOS must start the packet tunnel, which already
    // knows how to dial SoftEther when the config carries the bulb markers.
    let channel = FlutterMethodChannel(
      name: Self.softEtherChannel,
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleSoftEther(call, result: result)
    }
    self.softEtherChannel = channel

    super.awakeFromNib()
  }

  private func tunnelManager(_ completion: @escaping (NETunnelProviderManager?) -> Void) {
    NETunnelProviderManager.loadAllFromPreferences { managers, _ in
      let match = managers?.first { manager in
        (manager.protocolConfiguration as? NETunnelProviderProtocol)?
          .providerBundleIdentifier == Self.providerBundle
      }
      completion(match)
    }
  }

  private func waitForTunnel(
    _ manager: NETunnelProviderManager,
    deadline: Date,
    result: @escaping FlutterResult
  ) {
    let status = manager.connection.status
    if status == .connected || status == .reasserting {
      result(["ok": true, "detail": ""])
      return
    }
    if status == .invalid {
      result(["ok": false, "detail": "tunnel configuration is invalid"])
      return
    }
    if Date() >= deadline {
      result(["ok": false, "detail": "tunnel start timed out"])
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
      self?.waitForTunnel(manager, deadline: deadline, result: result)
    }
  }

  private func handleSoftEther(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]

    switch call.method {
    case "connect":
      let host = args["host"] as? String ?? ""
      let sni = args["sni"] as? String ?? "\(host).opengw.net"
      let port = args["port"] as? Int ?? 443
      guard !host.isEmpty else {
        result(["ok": false, "detail": "missing host"])
        return
      }
      // The packet tunnel reads these markers and hands the dial to its
      // SoftEther session instead of the OpenVPN adapter.
      let text = "# bulb-host \(host)\n# bulb-sni \(sni)\n# bulb-port \(port)\n"
      tunnelManager { existing in
        let manager = existing ?? NETunnelProviderManager()
        let proto = NETunnelProviderProtocol()
        proto.providerBundleIdentifier = Self.providerBundle
        proto.serverAddress = host
        proto.providerConfiguration = ["config": Data(text.utf8)]
        manager.protocolConfiguration = proto
        manager.localizedDescription = "BULBVPN"
        manager.isEnabled = true
        manager.saveToPreferences { error in
          if let error {
            result(["ok": false, "detail": error.localizedDescription])
            return
          }
          manager.loadFromPreferences { loadError in
            if let loadError {
              result(["ok": false, "detail": loadError.localizedDescription])
              return
            }
            do {
              try manager.connection.startVPNTunnel()
              // Only report success once the OS says the tunnel is up:
              // routing follows the extension's transition, and the Dart
              // side marks the session connected on this answer. Returning
              // early made the exit-IP lookup read the pre-tunnel address.
              self.waitForTunnel(
                manager,
                deadline: Date().addingTimeInterval(20),
                result: result
              )
            } catch {
              result(["ok": false, "detail": error.localizedDescription])
            }
          }
        }
      }

    case "disconnect":
      tunnelManager { manager in
        manager?.connection.stopVPNTunnel()
        result(nil)
      }

    case "status":
      tunnelManager { manager in
        guard let manager else {
          result([
            "running": false, "host": "", "reason": "", "carrierUp": false,
            "effectiveIp": "", "routeMode": "all", "routeAppCount": 0,
            "lockedDown": false,
          ])
          return
        }
        let status = manager.connection.status
        let running = status == .connected || status == .reasserting
        let carrier = running || status == .connecting
        result([
          "running": running,
          "host": manager.protocolConfiguration?.serverAddress ?? "",
          "reason": "",
          "carrierUp": carrier,
          "effectiveIp": "",
          "routeMode": "all",
          "routeAppCount": 0,
          "lockedDown": false,
        ])
      }

    case "bytesDown":
      tunnelManager { manager in
        guard let session = manager?.connection as? NETunnelProviderSession else {
          result(0)
          return
        }
        do {
          try session.sendProviderMessage(Data("OPENVPN_STATS".utf8)) { data in
            guard
              let data,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let down = json["totalDownload"] as? Int
            else {
              result(0)
              return
            }
            result(down)
          }
        } catch {
          result(0)
        }
      }

    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
