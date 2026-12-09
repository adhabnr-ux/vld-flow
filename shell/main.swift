// Native macOS shell for Flower (github.com/Ashwagandhae/debate-flow).
//
// Serves the prebuilt web app from inside the bundle over a private
// `flowerapp://` scheme in the system WebKit view, instead of shipping a whole
// Chromium the way the Electron build does. The page gets no network access
// (CSP plus a content blocker) except WebRTC for Flower's own sharing.
//
// VLD FLOW adds the flow archive, Open Flow, jump-to-flow and the timer
// alert on top of upstream Flower.

import Cocoa
import UniformTypeIdentifiers
import WebKit


let scheme = "flowerapp"
let host = "flower"
let startURL = URL(string: "\(scheme)://\(host)/app")!
let publicSite = "debate-flow.vercel.app"
let launchTime = Date()
let env = ProcessInfo.processInfo.environment
let smokeTest = env["FLOWER_SMOKE_TEST"] == "1"
let appName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String) ?? "Flower"
let webRoot = Bundle.main.resourceURL!.appendingPathComponent("web").standardizedFileURL

func isAppURL(_ url: URL?) -> Bool { url?.scheme == scheme && url?.host == host }

func openExternally(_ url: URL) {
	if ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
		NSWorkspace.shared.open(url)
	}
}

// MARK: - Bundled files over flowerapp://

final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
	// Everything the page loads comes from inside the app. 'unsafe-inline' is
	// needed because SvelteKit boots from an inline <script> and Svelte sets
	// inline styles. connect-src names no remote host, so nothing phones home.
	static let csp = [
		"default-src 'self'",
		"script-src 'self' 'unsafe-inline'",
		"style-src 'self' 'unsafe-inline'",
		"img-src 'self' data: blob:",
		"font-src 'self' data:",
		"connect-src 'self' data: blob:",
		"worker-src 'self' blob:",
		"object-src 'none'",
		"base-uri 'self'",
		"form-action 'none'",
		"frame-src 'none'",
	].joined(separator: "; ")

	static let mime: [String: String] = [
		"html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8",
		"mjs": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8",
		"json": "application/json; charset=utf-8", "txt": "text/plain; charset=utf-8",
		"svg": "image/svg+xml", "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
		"gif": "image/gif", "webp": "image/webp", "ico": "image/x-icon", "woff": "font/woff",
		"woff2": "font/woff2", "ttf": "font/ttf", "webmanifest": "application/manifest+json",
	]

	func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
		guard let url = task.request.url, url.host == host else { return notFound(task) }
		let path = url.path.isEmpty ? "/" : url.path
		for candidate in [path, path + ".html", (path as NSString).appendingPathComponent("index.html")] {
			let file = webRoot.appendingPathComponent(candidate).standardizedFileURL
			// Never serve anything outside the bundled web folder.
			guard file.path.hasPrefix(webRoot.path + "/") else { continue }
			var isDir: ObjCBool = false
			guard FileManager.default.fileExists(atPath: file.path, isDirectory: &isDir), !isDir.boolValue,
				let body = try? Data(contentsOf: file)
			else { continue }
			let type = Self.mime[file.pathExtension.lowercased()] ?? "application/octet-stream"
			let response = HTTPURLResponse(
				url: url, statusCode: 200, httpVersion: "HTTP/1.1",
				headerFields: [
					"Content-Type": type,
					"Content-Length": String(body.count),
					"Content-Security-Policy": Self.csp,
					"X-Content-Type-Options": "nosniff",
					"Cache-Control": "no-cache",
				])!
			task.didReceive(response)
			task.didReceive(body)
			task.didFinish()
			return
		}
		notFound(task)
	}

	func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

	private func notFound(_ task: WKURLSchemeTask) {
		let body = Data("Not found".utf8)
		let response = HTTPURLResponse(
			url: task.request.url ?? startURL, statusCode: 404, httpVersion: "HTTP/1.1",
			headerFields: ["Content-Type": "text/plain", "Content-Length": String(body.count)])!
		task.didReceive(response)
		task.didReceive(body)
		task.didFinish()
	}
}

// MARK: - Script injected into every page

// Flower downloads files by clicking a temporary <a download>. WebKit has no
// download UI of its own, so hand the bytes to the shell, which shows a Save
// panel. URL.revokeObjectURL is delayed so the blob is still readable.
let pageScript = """
(() => {
  const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.flowerDownload;
  if (!handler) return;
  const revoke = URL.revokeObjectURL.bind(URL);
  URL.revokeObjectURL = (u) => setTimeout(() => revoke(u), 30000);
  const click = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function () {
    if (!this.hasAttribute('download')) return click.call(this);
    const name = this.getAttribute('download') || 'download';
    fetch(this.href)
      .then((r) => r.arrayBuffer())
      .then((buf) => {
        const bytes = new Uint8Array(buf);
        let bin = '';
        for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
        handler.postMessage({ name, data: btoa(bin) });
      })
      .catch((e) => console.error('download failed', e));
  };
})();
"""

// MARK: - Messages from the page

final class Bridge: NSObject, WKScriptMessageHandler {
	static let shared = Bridge()
	var onSmokeDownload: ((String, Data) -> Void)?
	var onSmokeArchive: ((URL) -> Void)?
	var timerAlerts = 0
	var timerWarnings = 0
	var smokeStep = "start"

	func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
		switch message.name {
		case "flowerSmokeStep":
			smokeStep = String(describing: message.body)
		case "flowerDownload":
			guard let body = message.body as? [String: Any], let name = body["name"] as? String,
				let b64 = body["data"] as? String, let data = Data(base64Encoded: b64)
			else { return }
			save(data, suggestedName: name, from: message.webView?.window)
		case "flowerArchive":
			guard let body = message.body as? [String: Any] else { return }
			Archive.shared.store(body)
		case "flowerTimer":
			let kind = message.body as? String ?? "done"
			if kind == "done" { timerAlerts += 1 } else { timerWarnings += 1 }
			TimerAlert.fire(kind)
		default:
			break
		}
	}

	private func save(_ data: Data, suggestedName: String, from window: NSWindow?) {
		let name = (suggestedName as NSString).lastPathComponent
		if smokeTest {
			onSmokeDownload?(name, data)
			return
		}
		let panel = NSSavePanel()
		panel.nameFieldStringValue = name.isEmpty ? "download" : name
		panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
		panel.canCreateDirectories = true
		let write: (NSApplication.ModalResponse) -> Void = { response in
			guard response == .OK, let url = panel.url else { return }
			do { try data.write(to: url, options: .atomic) } catch { NSAlert(error: error).runModal() }
		}
		if let window { panel.beginSheetModal(for: window, completionHandler: write) } else { write(panel.runModal()) }
	}
}

// MARK: - Flow archive

/// Keeps every flow as a JSON file, one per flow session, named by when it
/// was started and what its tabs are called. Upstream Flower only keeps the
/// 20 most recent flows; the archive keeps all of them.
final class Archive {
	static let shared = Archive()
	let folder: URL = {
		if let dir = env["FLOWER_ARCHIVE_DIR"] { return URL(fileURLWithPath: dir, isDirectory: true) }
		let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
		return support.appendingPathComponent(appName, isDirectory: true).appendingPathComponent(
			"Flow Archive", isDirectory: true)
	}()
	private let namesKey = "archiveFileNames"
	private var names: [String: String] {
		get { smokeTest ? smokeNames : (UserDefaults.standard.dictionary(forKey: namesKey) as? [String: String] ?? [:]) }
		set { if smokeTest { smokeNames = newValue } else { UserDefaults.standard.set(newValue, forKey: namesKey) } }
	}
	private var smokeNames: [String: String] = [:]

	func store(_ body: [String: Any]) {
		guard let key = body["key"] as? String, let json = body["json"] as? String else { return }
		let created = (body["created"] as? String).flatMap { ISO8601DateFormatter.flower.date(from: $0) } ?? Date()
		let tabs = (body["names"] as? [String] ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
			.filter { !$0.isEmpty }
		var label = tabs.joined(separator: ", ")
		if label.isEmpty { label = "untitled" }
		label = String(label.unicodeScalars.map { CharacterSet(charactersIn: "/:\\\0").contains($0) ? "-" : Character($0) }.prefix(80))
		let stamp = DateFormatter.flowerFile.string(from: created)
		do {
			try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
			var map = names
			let wanted = "\(stamp) \(label)"
			var fileName = map[key]
			let currentBase = fileName.map { ($0 as NSString).deletingPathExtension }
			if currentBase?.hasPrefix(wanted) != true {
				// New flow, or its tabs were renamed: pick a free file name.
				var candidate = "\(wanted).json"
				var n = 2
				while FileManager.default.fileExists(atPath: folder.appendingPathComponent(candidate).path),
					candidate != fileName
				{
					candidate = "\(wanted) (\(n)).json"
					n += 1
				}
				if let old = fileName, old != candidate {
					try? FileManager.default.moveItem(
						at: folder.appendingPathComponent(old), to: folder.appendingPathComponent(candidate))
				}
				fileName = candidate
				map[key] = candidate
				names = map
			}
			let url = folder.appendingPathComponent(fileName!)
			try Data(json.utf8).write(to: url, options: .atomic)
			Bridge.shared.onSmokeArchive?(url)
		} catch {
			NSLog("Flower archive: \(error.localizedDescription)")
		}
	}

	func reveal() {
		try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
		NSWorkspace.shared.open(folder)
	}
}

extension ISO8601DateFormatter {
	static let flower: ISO8601DateFormatter = {
		let f = ISO8601DateFormatter()
		f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
		return f
	}()
}

extension DateFormatter {
	static let flowerFile: DateFormatter = {
		let f = DateFormatter()
		f.locale = Locale(identifier: "en_US_POSIX")
		f.dateFormat = "yyyy-MM-dd HH.mm"
		return f
	}()
}

// MARK: - Timer alert

enum TimerAlert {
	static var soundOn: Bool {
		get { UserDefaults.standard.object(forKey: "timerChime") as? Bool ?? true }
		set { UserDefaults.standard.set(newValue, forKey: "timerChime") }
	}
	static var warnOn: Bool {
		get { UserDefaults.standard.object(forKey: "timerWarning") as? Bool ?? true }
		set { UserDefaults.standard.set(newValue, forKey: "timerWarning") }
	}
	/// "warn": 30 seconds left, a soft tick. "done": time's up, a chime and a
	/// Dock bounce if VLD FLOW is in the background.
	static func fire(_ kind: String) {
		if smokeTest { return }
		if kind == "warn" {
			if warnOn { NSSound(named: "Tink")?.play() }
			return
		}
		if soundOn { NSSound(named: "Glass")?.play() }
		if !NSApp.isActive { NSApp.requestUserAttention(.informationalRequest) }
	}
}

// MARK: - Windows

let blockRemoteRules = """
[{"trigger":{"url-filter":"^https?:"},"action":{"type":"block"}},
 {"trigger":{"url-filter":"^wss?:"},"action":{"type":"block"}}]
"""

final class FlowerWindow: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
	static var all: [FlowerWindow] = []
	static var ruleList: WKContentRuleList?
	static let schemeHandler = BundleSchemeHandler()

	let window: NSWindow
	let webView: WKWebView
	private var closeConfirmed = false
	private var titleObservation: NSKeyValueObservation?
	private var loaded = false
	var onLoad: (() -> Void)?

	static var front: FlowerWindow? {
		all.first { $0.window.isKeyWindow } ?? all.first { $0.window.isMainWindow } ?? all.last
	}

	@discardableResult
	static func open(_ url: URL = startURL) -> FlowerWindow {
		let w = FlowerWindow(url: url)
		all.append(w)
		return w
	}

	init(url: URL) {
		let config = WKWebViewConfiguration()
		config.websiteDataStore = smokeTest ? .nonPersistent() : .default()
		config.setURLSchemeHandler(Self.schemeHandler, forURLScheme: scheme)
		let content = config.userContentController
		content.addUserScript(WKUserScript(source: pageScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
		content.add(Bridge.shared, name: "flowerDownload")
		if smokeTest { content.add(Bridge.shared, name: "flowerSmokeStep") }
		content.add(Bridge.shared, name: "flowerArchive")
		content.add(Bridge.shared, name: "flowerTimer")
		if let rules = Self.ruleList { content.add(rules) }
		if #available(macOS 12.3, *) { config.preferences.isElementFullscreenEnabled = true }

		webView = WKWebView(frame: .zero, configuration: config)
		webView.allowsBackForwardNavigationGestures = false
		webView.allowsMagnification = false
		if #available(macOS 13.3, *) { webView.isInspectable = true }
		let zoom = UserDefaults.standard.double(forKey: "pageZoom")
		if zoom > 0 { webView.pageZoom = zoom }

		let style: NSWindow.StyleMask = smokeTest ? [.borderless] : [.titled, .closable, .miniaturizable, .resizable]
		window = NSWindow(
			contentRect: NSRect(x: 0, y: 0, width: 1360, height: 860), styleMask: style, backing: .buffered, defer: false)
		super.init()

		window.title = appName
		window.minSize = NSSize(width: 640, height: 420)
		window.isReleasedWhenClosed = false
		window.tabbingMode = .preferred
		window.contentView = webView
		window.delegate = self
		// Match Flower's own back background so a new window doesn't flash white.
		let bg = NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
			? NSColor(white: 0.10, alpha: 1) : NSColor(white: 0.95, alpha: 1) }
		window.backgroundColor = bg
		webView.underPageBackgroundColor = bg
		if !smokeTest {
			if Self.all.isEmpty, window.setFrameUsingName("FlowerMain") == false { window.center() }
			if Self.all.isEmpty { window.setFrameAutosaveName("FlowerMain") }
			else if let last = Self.all.last?.window {
				window.setFrameTopLeftPoint(NSPoint(x: last.frame.minX + 24, y: last.frame.maxY - 24))
			}
		}
		webView.navigationDelegate = self
		webView.uiDelegate = self
		// The page sets its title to the round ("Aff vs Jane Doe, Round 3").
		titleObservation = webView.observe(\.title) { [weak self] wv, _ in
			let t = wv.title ?? ""
			self?.window.title = t.isEmpty || t == appName ? appName : "\(appName): \(t)"
		}
		webView.load(URLRequest(url: url))

		if smokeTest {
			// On screen but nearly transparent and click-through: WebKit stalls
			// focus and scrolling in a window that is never drawn, so an
			// off-screen window can't exercise the real code paths.
			if env["FLOWER_SMOKE_VISIBLE"] != "1" {
				window.alphaValue = 0.01
				window.ignoresMouseEvents = true
			}
			window.setFrame(NSRect(x: 0, y: 0, width: 1100, height: 760), display: false)
			window.orderBack(nil)
		} else {
			// Show once the page has drawn, or after a second at the latest.
			DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.show() }
		}
	}

	private func show() {
		guard !smokeTest, !window.isVisible, Self.all.contains(self) else { return }
		window.makeKeyAndOrderFront(nil)
	}

	// MARK: Save before closing

	/// Upstream saves at most every 5 seconds and relies on the browser's
	/// "leave site?" prompt. Here we save right before the window goes away.
	func saveNow(_ done: @escaping () -> Void) {
		var finished = false
		let finish = { if !finished { finished = true; done() } }
		webView.evaluateJavaScript(
			"typeof window.__flowerBeforeClose === 'function' ? window.__flowerBeforeClose() : false"
		) { _, _ in finish() }
		DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: finish)
	}

	func windowShouldClose(_ sender: NSWindow) -> Bool {
		if closeConfirmed || !loaded { return true }
		saveNow { [weak self] in
			self?.closeConfirmed = true
			self?.window.close()
		}
		return false
	}

	func windowWillClose(_ notification: Notification) {
		Self.all.removeAll { $0 === self }
		webView.configuration.userContentController.removeAllScriptMessageHandlers()
	}

	// MARK: Navigation

	func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
		loaded = true
		show()
		let callback = onLoad
		onLoad = nil
		callback?()
	}

	func webView(
		_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
		decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
	) {
		guard let url = action.request.url else { return decisionHandler(.cancel) }
		if isAppURL(url) || url.scheme == "about" || url.scheme == "blob" || url.scheme == "data" {
			return decisionHandler(.allow)
		}
		openExternally(url)
		decisionHandler(.cancel)
	}

	func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
		// The page crashed; reload it. Flows were autosaved on disk.
		webView.load(URLRequest(url: startURL))
	}

	// MARK: UI

	func webView(
		_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
		for action: WKNavigationAction, windowFeatures: WKWindowFeatures
	) -> WKWebView? {
		if let url = action.request.url {
			if isAppURL(url) { FlowerWindow.open(url) } else { openExternally(url) }
		}
		return nil
	}

	func webViewDidClose(_ webView: WKWebView) {
		closeConfirmed = true
		window.close()
	}

	func webView(
		_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
		initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void
	) {
		let alert = NSAlert()
		alert.messageText = message
		alert.beginSheetModal(for: window) { _ in completionHandler() }
	}

	func webView(
		_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
		initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void
	) {
		if smokeTest { return completionHandler(true) }
		let alert = NSAlert()
		alert.messageText = message
		alert.addButton(withTitle: "OK")
		alert.addButton(withTitle: "Cancel")
		alert.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn) }
	}

	func webView(
		_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?,
		initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void
	) {
		let alert = NSAlert()
		alert.messageText = prompt
		let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
		field.stringValue = defaultText ?? ""
		alert.accessoryView = field
		alert.addButton(withTitle: "OK")
		alert.addButton(withTitle: "Cancel")
		alert.beginSheetModal(for: window) { completionHandler($0 == .alertFirstButtonReturn ? field.stringValue : nil) }
	}

	// <input type="file">: Flower's "choose file from computer".
	func webView(
		_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
		initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void
	) {
		let panel = NSOpenPanel()
		panel.allowsMultipleSelection = parameters.allowsMultipleSelection
		panel.canChooseDirectories = false
		panel.allowedContentTypes = [.json]
		panel.beginSheetModal(for: window) { completionHandler($0 == .OK ? panel.urls : nil) }
	}

	// Camera and microphone are never needed.
	@available(macOS 12.0, *)
	func webView(
		_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
		initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
		decisionHandler: @escaping (WKPermissionDecision) -> Void
	) {
		decisionHandler(.deny)
	}

	func run(_ js: String) {
		webView.evaluateJavaScript(js, completionHandler: nil)
	}
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
	private var pendingFiles: [URL] = []
	private var ready = false

	func applicationDidFinishLaunching(_ notification: Notification) {
		buildMenu()
		WKContentRuleListStore.default().compileContentRuleList(
			forIdentifier: "flower-block-remote", encodedContentRuleList: blockRemoteRules
		) { [self] list, error in
			if let error { NSLog("Flower: content blocker failed: \(error.localizedDescription)") }
			FlowerWindow.ruleList = list
			let first = FlowerWindow.open()
			if smokeTest {
				SmokeTest.run(first)
			} else {
				first.onLoad = { [weak self] in
					self?.ready = true
					self?.deliverPendingFiles()
				}
			}
		}
	}

	func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
		if !flag && ready { FlowerWindow.open() }
		return true
	}

	func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { smokeTest }

	func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
		let windows = FlowerWindow.all
		if smokeTest || windows.isEmpty { return .terminateNow }
		let group = DispatchGroup()
		for w in windows {
			group.enter()
			w.saveNow { group.leave() }
		}
		group.notify(queue: .main) { NSApp.reply(toApplicationShouldTerminate: true) }
		return .terminateLater
	}

	// Files opened from Finder or dropped on the Dock icon.
	func application(_ application: NSApplication, open urls: [URL]) {
		pendingFiles += urls.filter { $0.isFileURL }
		deliverPendingFiles()
	}

	private func deliverPendingFiles() {
		guard ready, !pendingFiles.isEmpty else { return }
		let files = pendingFiles
		pendingFiles = []
		let target = FlowerWindow.front ?? FlowerWindow.open()
		for url in files { openFlowFile(url, in: target) }
	}

	// MARK: Menu actions

	@objc func newWindow(_ sender: Any?) { FlowerWindow.open() }

	@objc func openShareLink(_ sender: Any?) {
		let text = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
		var target: URL?
		if let u = URL(string: text), let comps = URLComponents(url: u, resolvingAgainstBaseURL: false) {
			let fromSite = u.scheme == "https" && u.host == publicSite
			let param = comps.queryItems?.first { $0.name == "join" || $0.name == "confirm" }
			if fromSite || isAppURL(u), let param, let value = param.value {
				var local = URLComponents(url: startURL, resolvingAgainstBaseURL: false)!
				local.queryItems = [URLQueryItem(name: param.name, value: value)]
				target = local.url
			}
		}
		guard let target else {
			let alert = NSAlert()
			alert.messageText = "No Flower share link on the clipboard"
			alert.informativeText =
				"Copy a join or confirm link (it starts with https://\(publicSite)/app?join= or ?confirm=), then choose File › Open Share Link from Clipboard again."
			alert.runModal()
			return
		}
		FlowerWindow.open(target)
	}

	@objc func reloadPage(_ sender: Any?) {
		guard let w = FlowerWindow.front else { return }
		w.saveNow { w.webView.reload() }
	}

	@objc func zoomIn(_ sender: Any?) { setZoom { min($0 + 0.1, 3) } }
	@objc func zoomOut(_ sender: Any?) { setZoom { max($0 - 0.1, 0.5) } }
	@objc func actualSize(_ sender: Any?) { setZoom { _ in 1 } }
	private func setZoom(_ change: (CGFloat) -> CGFloat) {
		guard let w = FlowerWindow.front else { return }
		let z = (change(w.webView.pageZoom) * 10).rounded() / 10
		for other in FlowerWindow.all { other.webView.pageZoom = z }
		UserDefaults.standard.set(Double(z), forKey: "pageZoom")
	}

	@objc func openGitHub(_ sender: Any?) {
		NSWorkspace.shared.open(URL(string: "https://github.com/Ashwagandhae/debate-flow")!)
	}

	@objc func openFlow(_ sender: Any?) {
		let panel = NSOpenPanel()
		panel.allowedContentTypes = [.json]
		panel.allowsMultipleSelection = false
		panel.directoryURL = Archive.shared.folder
		let target = FlowerWindow.front
		let handle: (NSApplication.ModalResponse) -> Void = { [weak self] r in
			guard r == .OK, let url = panel.url else { return }
			self?.openFlowFile(url, in: target ?? FlowerWindow.open())
		}
		if let window = target?.window { panel.beginSheetModal(for: window, completionHandler: handle) }
		else { handle(panel.runModal()) }
	}

	func openFlowFile(_ url: URL, in window: FlowerWindow) {
		guard let text = try? String(contentsOf: url, encoding: .utf8),
			let literal = try? String(data: JSONSerialization.data(withJSONObject: [text]), encoding: .utf8)
		else { return }
		let call = "window.__flowerOpenJson && window.__flowerOpenJson(\(literal)[0])"
		if window.webView.isLoading { window.onLoad = { window.run(call) } } else { window.run(call) }
		NSDocumentController.shared.noteNewRecentDocumentURL(url)
	}

	@objc func showArchive(_ sender: Any?) { Archive.shared.reveal() }
	@objc func jumpToFlow(_ sender: Any?) { FlowerWindow.front?.run("window.__flowerQuickSwitch && window.__flowerQuickSwitch()") }
	@objc func toggleChime(_ sender: Any?) { TimerAlert.soundOn.toggle() }
	@objc func toggleWarning(_ sender: Any?) { TimerAlert.warnOn.toggle() }

	// Varsity LD, mid-round.
	@objc func newRound(_ sender: Any?) { (FlowerWindow.front ?? FlowerWindow.open()).run("window.__vldNewRound && window.__vldNewRound()") }
	@objc func checklist(_ sender: Any?) { FlowerWindow.front?.run("window.__vldChecklist && window.__vldChecklist()") }
	@objc func myPrep(_ sender: Any?) { FlowerWindow.front?.run("window.__vldMyPrep && window.__vldMyPrep()") }
	@objc func cxForAC(_ sender: Any?) { FlowerWindow.front?.run("window.__vldInsertCX && window.__vldInsertCX('AC')") }
	@objc func cxForNC(_ sender: Any?) { FlowerWindow.front?.run("window.__vldInsertCX && window.__vldInsertCX('NC')") }
	@objc func unanswered(_ sender: Any?) { FlowerWindow.front?.run("window.__vldUnanswered && window.__vldUnanswered()") }
	@objc func toggleNotes(_ sender: Any?) { FlowerWindow.front?.run("window.__vldToggleNotes && window.__vldToggleNotes()") }
	@objc func speechTimer(_ sender: Any?) { timer("speech") }
	@objc func nextSpeech(_ sender: Any?) { timer("next") }
	@objc func affPrep(_ sender: Any?) { timer("aff") }
	@objc func negPrep(_ sender: Any?) { timer("neg") }
	private func timer(_ which: String) {
		FlowerWindow.front?.run("window.__vldTimer && window.__vldTimer('\(which)')")
	}

	func validateMenuItem(_ item: NSMenuItem) -> Bool {
		if item.action == #selector(toggleChime(_:)) { item.state = TimerAlert.soundOn ? .on : .off }
		if item.action == #selector(toggleWarning(_:)) { item.state = TimerAlert.warnOn ? .on : .off }
		let needsWindow: [Selector] = [
			#selector(jumpToFlow(_:)), #selector(unanswered(_:)), #selector(toggleNotes(_:)), #selector(speechTimer(_:)),
			#selector(checklist(_:)), #selector(myPrep(_:)), #selector(cxForAC(_:)), #selector(cxForNC(_:)),
			#selector(nextSpeech(_:)), #selector(affPrep(_:)), #selector(negPrep(_:)),
		]
		if let action = item.action, needsWindow.contains(action) { return FlowerWindow.front != nil }
		return true
	}

	// MARK: Menu

	private func buildMenu() {
		let main = NSMenu()
		func add(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
			let menu = NSMenu(title: title)
			items.forEach(menu.addItem)
			let holder = NSMenuItem()
			holder.submenu = menu
			main.addItem(holder)
			return menu
		}
		func item(_ title: String, _ action: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
			let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
			i.keyEquivalentModifierMask = mods
			i.target = target ?? (action.map { responds(to: $0) } == true ? self : nil)
			return i
		}

		_ = add(appName, [
			item("About \(appName)", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), target: NSApp),
			.separator(),
			item("Hide \(appName)", #selector(NSApplication.hide(_:)), "h", target: NSApp),
			item("Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option], target: NSApp),
			item("Show All", #selector(NSApplication.unhideAllApplications(_:)), target: NSApp),
			.separator(),
			item("Quit \(appName)", #selector(NSApplication.terminate(_:)), "q", target: NSApp),
		])

		var file = [item("New Window", #selector(newWindow(_:)), "n")]
		file += [item("Open Flow…", #selector(openFlow(_:)), "o")]
		file += [item("Open Share Link from Clipboard", #selector(openShareLink(_:)))]
		file += [item("Show Flow Archive", #selector(showArchive(_:)))]
		file += [.separator(), item("Close Window", #selector(NSWindow.performClose(_:)), "w")]
		_ = add("File", file)

		// No Undo/Redo items: Flower handles Cmd+Z itself.
		_ = add("Edit", [
			item("Cut", #selector(NSText.cut(_:)), "x"),
			item("Copy", #selector(NSText.copy(_:)), "c"),
			item("Paste", #selector(NSText.paste(_:)), "v"),
			item("Paste and Match Style", #selector(NSTextView.pasteAsPlainText(_:)), "v", [.command, .option, .shift]),
			item("Delete", #selector(NSText.delete(_:))),
			item("Select All", #selector(NSText.selectAll(_:)), "a"),
		])

		_ = add("Round", [
			item("New Round…", #selector(newRound(_:)), "n", [.command, .shift]),
			.separator(),
			item("Speech Checklist…", #selector(checklist(_:)), "l"),
			item("Unanswered Arguments…", #selector(unanswered(_:)), "u"),
			item("Jump to Flow…", #selector(jumpToFlow(_:)), "k"),
			.separator(),
			item("Add CX Questions for the AC", #selector(cxForAC(_:))),
			item("Add CX Questions for the NC", #selector(cxForNC(_:))),
			item("Show or Hide Notes", #selector(toggleNotes(_:)), "j"),
		])

		_ = add("Timer", [
			item("Start or Pause Speech Timer", #selector(speechTimer(_:)), "t"),
			item("Next Speech", #selector(nextSpeech(_:)), "]"),
			.separator(),
			item("Start or Pause My Prep", #selector(myPrep(_:)), "p"),
			item("Start or Pause Aff Prep", #selector(affPrep(_:)), "1"),
			item("Start or Pause Neg Prep", #selector(negPrep(_:)), "2"),
			.separator(),
			item("Tick at 30 Seconds Left", #selector(toggleWarning(_:))),
			item("Chime When Time Is Up", #selector(toggleChime(_:))),
		])

		var view = [
			item("Reload", #selector(reloadPage(_:)), "r"),
			.separator(),
			item("Actual Size", #selector(actualSize(_:)), "0"),
			item("Zoom In", #selector(zoomIn(_:)), "="),
			item("Zoom Out", #selector(zoomOut(_:)), "-"),
			.separator(),
		]
		view += [item("Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])]
		_ = add("View", view)

		let windowMenu = add("Window", [
			item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
			item("Zoom", #selector(NSWindow.performZoom(_:))),
			.separator(),
			item("Bring All to Front", #selector(NSApplication.arrangeInFront(_:)), target: NSApp),
		])
		let help = add("Help", [item("Flower (the app VLD FLOW is built on)", #selector(openGitHub(_:)))])

		NSApp.mainMenu = main
		NSApp.windowsMenu = windowMenu
		NSApp.helpMenu = help
	}
}

// MARK: - Self-test (FLOWER_SMOKE_TEST=1)

/// Loads the app hidden with throwaway storage, makes two flows with the same
/// name, exports them to Excel through Flower's own buttons, and checks
/// the archive, jump-to-flow and file opening. Writes JSON to
/// FLOWER_SMOKE_RESULT and exits 0 on success.
enum SmokeTest {
	static var result: [String: Any] = [:]
	static var started: Date { launchTime }

	static func finish(_ ok: Bool) {
		result["ok"] = ok
		result["seconds"] = (Date().timeIntervalSince(started) * 10).rounded() / 10
		let data = (try? JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])) ?? Data("{}".utf8)
		if let path = env["FLOWER_SMOKE_RESULT"] { try? data.write(to: URL(fileURLWithPath: path)) }
		print(String(data: data, encoding: .utf8) ?? "")
		exit(ok ? 0 : 1)
	}

	static func fail(_ why: String) {
		result["error"] = why
		finish(false)
	}

	static func run(_ w: FlowerWindow) {
		DispatchQueue.main.asyncAfter(deadline: .now() + 60) {
			fail("timed out after 60s at step \(Bridge.shared.smokeStep)")
		}
		w.onLoad = {
			result["loadSeconds"] = (Date().timeIntervalSince(started) * 100).rounded() / 100
			DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { phase1(w) }
		}
	}

	static func js(_ w: FlowerWindow, _ body: String, _ done: @escaping ([String: Any]) -> Void) {
		w.webView.callAsyncJavaScript(body, arguments: [:], in: nil, in: .page) { r in
			switch r {
			case .success(let v): done(v as? [String: Any] ?? ["value": String(describing: v)])
			case .failure(let e):
				let info = (e as NSError).userInfo
				let msg = info["WKJavaScriptExceptionMessage"] ?? e.localizedDescription
				let line = info["WKJavaScriptExceptionLineNumber"].map { " (line \($0))" } ?? ""
				fail("script error: \(msg)\(line)")
			}
		}
	}

	static let helpers = """
	const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
	const byText = (t) => [...document.querySelectorAll('button')].find((b) => b.innerText.trim() === t);
	"""

	/// FLOWER_SMOKE_SNAPSHOT=<dir>: after the checks, save PNGs of a sample
	/// round (main view with timers, and the unanswered panel) in both themes.
	static func snapshots(_ w: FlowerWindow, _ dir: String) {
		// A sample LD round: the NC skipped C1 (aff extends it), the 1AR
		// answered T but not the DA, and the 1AR's util answer needs a 2NR answer.
		js(w, helpers + """
		const nodes = { root: { value: { tag: 'root' }, level: -1, parent: null, children: [] } };
		let n = 0;
		const id = () => crypto.randomUUID();
		const flow = (name, cols, invert) => { const f = id(); nodes[f] = { value: { tag: 'flow', content: name, invert, columns: cols }, level: 0, parent: 'root', children: [] }; nodes.root.children.push(f); return f; };
		const box = (parent, flowId, text) => { const b = id(); nodes[b] = { value: { tag: 'box', content: text, flowId }, level: nodes[parent].level + 1, parent, children: [] }; nodes[parent].children.push(b); return b; };
		const ac = flow('Kant AC', ['AC', 'NC', '1AR', '2NR', '2AR'], false);
		const fw = box(ac, ac, 'Framework: Kantian ethics, only universalizable maxims bind');
		const util = box(fw, ac, 'Util: consequences are all that matter');
		box(util, ac, 'Util collapses to aggregation, which is incoherent');
		box(ac, ac, 'C1: lying to secure a benefit fails universalizability');
		const nc = flow('Util NC', ['NC', '1AR', '2NR', '2AR'], true);
		const t = box(nc, nc, 'T: must defend the whole resolution');
		box(t, nc, 'We meet: the aff defends the whole res');
		box(nc, nc, 'DA: banning lies kills diplomacy, extinction');
		window.__flowerOpenJson(JSON.stringify({ version: 1, nodes, sideDocText: 'Round: Round 4\\nSide: Aff\\nOpponent: Jane Doe\\nJudge: Lee\\n\\nCX on the NC\\n- What is your standard, and how does it compare to mine?\\n- Which offense links to which framework?\\n' }));
		await sleep(900);
		return {};
		""") { _ in
			let shots: [(String, String)] = [("light", "main"), ("light", "checklist"), ("dark", "checklist"), ("light", "setup"), ("dark", "main")]
			func shoot(_ i: Int) {
				guard i < shots.count else { return finish(true) }
				let (theme, view) = shots[i]
				let open: String
				switch view {
				case "checklist":
					open = "window.__vldChecklist(); setTimeout(() => [...document.querySelectorAll('[role=tab]')].find((b) => b.innerText.trim() === '1AR')?.click(), 300);"
				case "setup": open = "window.__vldNewRound();"
				default: open = ""
				}
				let setup = "document.body.classList.toggle('dark', \(theme == "dark")); window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true })); setTimeout(() => { \(open) }, 450);"
				w.webView.evaluateJavaScript(setup) { _, _ in
					DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
						w.webView.takeSnapshot(with: nil) { image, _ in
							if let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
								let png = rep.representation(using: .png, properties: [:])
							{
								try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(theme)-\(view).png"))
							}
							shoot(i + 1)
						}
					}
				}
			}
			shoot(0)
		}
	}

	static func phase1(_ w: FlowerWindow) {
		var download: (String, Data)?
		Bridge.shared.onSmokeDownload = { download = ($0, $1) }
		js(w, helpers + """
		localStorage.setItem('__flower_smoke', 'ok');
		const info = {
		  title: document.title, url: location.href, secureContext: window.isSecureContext,
		  randomUUID: typeof crypto.randomUUID === 'function',
		  storage: localStorage.getItem('__flower_smoke'),
		  broadcastChannel: typeof BroadcastChannel === 'function'
		};
		try {
		  const pc = new RTCPeerConnection({ iceServers: [] });
		  pc.createDataChannel('x');
		  const offer = await pc.createOffer();
		  info.webrtc = !!(offer && offer.sdp);
		  pc.close();
		} catch (e) { info.webrtc = String(e); }
		try { await fetch('https://example.com/'); info.remoteBlocked = false; } catch { info.remoteBlocked = true; }
		info.ldSheets = ['AC', 'NC', 'T / theory', 'K', '1AR', '1AR theory', '2NR'].every((t) => byText(t));
		info.otherStyles = !!(byText('aff') || byText('neg') || byText('pro') || byText('con'));
		info.newRoundButton = !!byText('new round');
		for (let i = 0; i < 2; i++) {
		  const aff = byText('AC');
		  if (!aff) return { ...info, error: 'no AC sheet button' };
		  aff.click();
		  await sleep(800);
		  const title = [...document.querySelectorAll('textarea[placeholder="type name here"]')].find((t) => t.offsetParent !== null);
		  if (!title) return { ...info, error: 'no flow title box' };
		  title.focus();
		  title.dispatchEvent(new InputEvent('beforeinput', { bubbles: true, inputType: 'insertText', data: 'Same Name' }));
		  title.value = 'Same Name';
		  title.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertText', data: 'Same Name' }));
		  await sleep(300);
		}
		const icons = [...document.querySelectorAll('button')].filter((b) => b.innerText.trim() === '');
		if (!icons[2]) return { ...info, error: 'no file button' };
		icons[2].click();
		await sleep(800);
		const xlsx = byText('download as XLSX');
		if (!xlsx) return { ...info, error: 'no XLSX button' };
		xlsx.click();
		return info;
		""") { info in
			result.merge(info) { $1 }
			if let e = info["error"] as? String { return fail(e) }
			var waited = 0.0
			func poll() {
				if let (name, data) = download {
					let pk = data.prefix(2) == Data("PK".utf8)
					result["xlsx"] = ["name": name, "bytes": data.count, "zip": pk]
					guard pk && data.count > 1000 else { return fail("XLSX export is not a valid file") }
					let base = info["secureContext"] as? Bool == true && info["randomUUID"] as? Bool == true
						&& info["storage"] as? String == "ok" && info["broadcastChannel"] as? Bool == true
						&& info["webrtc"] as? Bool == true && info["remoteBlocked"] as? Bool == true
						&& (info["title"] as? String ?? "") == "VLD FLOW"
						&& info["ldSheets"] as? Bool == true && info["otherStyles"] as? Bool == false
						&& info["newRoundButton"] as? Bool == true
					guard base else { return fail("environment check failed") }
					phase2(w)
				} else if waited > 15 {
					fail("no download within 15s")
				} else {
					waited += 0.25
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: poll)
				}
			}
			poll()
		}
	}

	static func phase2(_ w: FlowerWindow) {
		var archived: URL?
		Bridge.shared.onSmokeArchive = { archived = $0 }
		js(w, helpers + """
		document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
		window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
		await sleep(500);
		const box = [...document.querySelectorAll('textarea[placeholder="type here"]')].find((t) => t.offsetParent !== null);
		if (!box) return { error: 'no box to type in' };
		box.focus();
		box.dispatchEvent(new InputEvent('beforeinput', { bubbles: true, inputType: 'insertText', data: 'extinction outweighs' }));
		box.value = 'extinction outweighs on magnitude';
		box.dispatchEvent(new InputEvent('input', { bubbles: true, inputType: 'insertText', data: 'extinction outweighs' }));
		await sleep(300);
		window.webkit.messageHandlers.flowerSmokeStep.postMessage('beforeClose');
		const saved = window.__flowerBeforeClose();
		window.webkit.messageHandlers.flowerSmokeStep.postMessage('timer');
		window.webkit.messageHandlers.flowerTimer.postMessage('done');
		if (typeof window.__flowerQuickSwitch !== 'function') return { saved, error: 'no jump-to-flow hook' };
		window.webkit.messageHandlers.flowerSmokeStep.postMessage('quick');
		window.__flowerQuickSwitch();
		window.webkit.messageHandlers.flowerSmokeStep.postMessage('quickOpened');
		await sleep(600);
		const input = document.querySelector('input[aria-label="Search flows"]');
		if (!input) return { saved, error: 'jump popup did not open' };
		const listed = document.querySelectorAll('[role="option"]').length;
		input.value = 'same';
		input.dispatchEvent(new Event('input', { bubbles: true }));
		await sleep(200);
		const filtered = document.querySelectorAll('[role="option"]').length;
		input.value = 'extinct';
		input.dispatchEvent(new Event('input', { bubbles: true }));
		await sleep(200);
		const boxHits = [...document.querySelectorAll('[role="option"] mark')].map((m) => m.textContent);
		input.value = 'same';
		input.dispatchEvent(new Event('input', { bubbles: true }));
		await sleep(200);
		window.webkit.messageHandlers.flowerSmokeStep.postMessage('enter');
		input.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }));
		await sleep(400);
		const closed = !document.querySelector('input[aria-label="Search flows"]');
		window.__vldUnanswered();
		await sleep(500);
		const unanswered = [...document.querySelectorAll('[data-answer-in]')].map((r) => r.getAttribute('data-answer-in') + ': ' + r.querySelector('.text').innerText);
		window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
		await sleep(500);
		await window.__vldTimer('speech');
		await sleep(1300);
		const timerInputs = [...document.querySelectorAll('input.minutes')];
		const speechRunning = timerInputs.length === 3 && timerInputs[2].disabled;
		const speeches = [...document.querySelectorAll('button.speech')].map((b) => b.innerText.trim()).join(' ');
		await window.__vldTimer('speech');
		await sleep(300);
		const speechPaused = !timerInputs[2].disabled;
		// Speech checklist for the NC: the AC argument must show up under "Answer".
		await window.__vldTimer('next');
		await window.__vldTimer('next');
		await sleep(200);
		window.__vldChecklist();
		await sleep(600);
		const checklist = [...document.querySelectorAll('section.answer .text')].map((t) => t.innerText);
		const checklistTitle = document.querySelector('section.answer h2')?.innerText ?? '';
		window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
		await sleep(500);
		// Only LD files open.
		const policy = { version: 1, nodes: { root: { value: { tag: 'root' }, level: -1, parent: null, children: ['f1'] },
		  f1: { value: { tag: 'flow', content: 'policy', invert: false, columns: ['1AC', '1NC', '2AC'] }, level: 0, parent: 'root', children: [] } } };
		window.__flowerOpenJson(JSON.stringify(policy));
		await sleep(600);
		const refusedPolicy = document.body.innerText.includes("isn't Lincoln-Douglas");
		window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
		await sleep(500);
		// New round: the setup asks for a side first.
		window.__vldNewRound();
		await sleep(600);
		const setupAsksSide = byText('Pick your side to start') !== undefined;
		window.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape', bubbles: true }));
		await sleep(500);
		window.__vldStartRound({ side: 'aff', opponent: 'Test Opp', judge: 'Judge J', round: 'Round 1' });
		await sleep(1200);
		const sheets = window.__vldSheets();
		const title = document.title;
		window.__vldMyPrep();
		await sleep(1200);
		const prepInputs = [...document.querySelectorAll('input.minutes')];
		const myPrepRunning = prepInputs.length === 3 && prepInputs[0].disabled && !prepInputs[1].disabled;
		window.__vldMyPrep();
		await sleep(300);
		window.__vldInsertCX('NC');
		await sleep(600);
		const notes = [...document.querySelectorAll('textarea')].map((t) => t.value).find((v) => v.includes('Opponent: Test Opp')) ?? '';
		const cxInserted = notes.includes('CX on the NC') && notes.includes('RVIs');
		return { checklist, checklistTitle, refusedPolicy, setupAsksSide, title, myPrepRunning, cxInserted, unanswered, speechRunning, speechPaused, speeches, sheets, saved, listed, filtered, boxHits, closed, openHook: typeof window.__flowerOpenJson === 'function' };
		""") { info in
			result["pro"] = info
			if let e = info["error"] as? String { return fail(e) }
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
				guard let url = archived, let text = try? String(contentsOf: url, encoding: .utf8),
					text.contains("Same Name")
				else { return fail("flow was not archived") }
				result["archiveFile"] = url.lastPathComponent
				let ok = info["saved"] as? Bool == true && info["listed"] as? Int == 2 && info["filtered"] as? Int == 2
					&& (info["boxHits"] as? [String])?.contains("extinct") == true
					&& info["closed"] as? Bool == true && info["openHook"] as? Bool == true
					&& Bridge.shared.timerAlerts == 1
					&& (info["unanswered"] as? [String])?.contains { $0.hasPrefix("NC: extinction") } == true
					&& info["speechRunning"] as? Bool == true && info["speechPaused"] as? Bool == true
					&& info["speeches"] as? String == "AC CX NC CX 1AR 2NR 2AR"
					&& info["sheets"] as? [String] == ["AC NC 1AR 2NR 2AR", "NC 1AR 2NR 2AR"]
					&& (info["checklist"] as? [String])?.contains { $0.hasPrefix("extinction") } == true
					&& info["checklistTitle"] as? String == "Answer in your NC 1"
					&& info["refusedPolicy"] as? Bool == true && info["setupAsksSide"] as? Bool == true
					&& info["title"] as? String == "Aff vs Test Opp, Round 1"
					&& info["myPrepRunning"] as? Bool == true && info["cxInserted"] as? Bool == true
				guard ok else { return fail("VLD FLOW feature check failed") }
				if let dir = env["FLOWER_SMOKE_SNAPSHOT"] { snapshots(w, dir) } else { finish(true) }
			}
		}
	}
}

// MARK: - main

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(smokeTest ? .accessory : .regular)
app.run()
