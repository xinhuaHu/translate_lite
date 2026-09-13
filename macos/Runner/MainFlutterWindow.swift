import Cocoa
import CoreGraphics
import FlutterMacOS
import Vision

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // 划词捕获：宿主替用户按一次 ⌘C，把别处选中的文字取回来。
    // 事件必须在我们的窗口抢焦点之前发出去，所以 Dart 侧的顺序是先抓后显示。
    let selectionChannel = FlutterMethodChannel(
      name: "ftl/selection",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    selectionChannel.setMethodCallHandler { call, result in
      guard call.method == "copySelection" else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let text = MainFlutterWindow.copySelectionViaCmdC()
        DispatchQueue.main.async { result(text) }
      }
    }

    // 截图 OCR：识别交给系统 Vision，离线可用。
    let ocrChannel = FlutterMethodChannel(
      name: "ftl/screenshot",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    ocrChannel.setMethodCallHandler { call, result in
      guard call.method == "recognizeFile" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      let path = args["path"] as? String ?? ""
      DispatchQueue.global(qos: .userInitiated).async {
        let text = MainFlutterWindow.recognizeText(atPath: path)
        DispatchQueue.main.async { result(text) }
      }
    }

    super.awakeFromNib()
  }

  /// 模拟 ⌘C 并等待剪贴板变化。
  /// 需要「辅助功能」权限：没权限时 CGEvent 会被系统丢弃，这里超时返回 nil。
  private static func copySelectionViaCmdC() -> String? {
    let pasteboard = NSPasteboard.general
    let before = pasteboard.changeCount

    guard
      let source = CGEventSource(stateID: .combinedSessionState),
      let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: true),
      let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x08, keyDown: false)
    else { return nil }

    keyDown.flags = .maskCommand
    keyUp.flags = .maskCommand
    keyDown.post(tap: .cghidEventTap)
    keyUp.post(tap: .cghidEventTap)

    let deadline = Date().addingTimeInterval(0.6)
    while Date() < deadline {
      if pasteboard.changeCount != before {
        return pasteboard.string(forType: .string)
      }
      Thread.sleep(forTimeInterval: 0.02)
    }
    return nil
  }

  /// 用 Vision 做离线文字识别，中英日韩都认。
  private static func recognizeText(atPath path: String) -> String? {
    guard
      let image = NSImage(contentsOfFile: path),
      let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    else { return nil }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR"]

    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
    do {
      try handler.perform([request])
    } catch {
      return nil
    }

    guard let observations = request.results else { return nil }
    let lines = observations.compactMap { $0.topCandidates(1).first?.string }
    return lines.isEmpty ? nil : lines.joined(separator: "\n")
  }
}
