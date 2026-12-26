import AppKit
import NerdDeckCore
import NerdDeckSystem
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let store: ConfigStore
    private let runtime: DeckRuntime
    private let microphones = Microphones()
    private let calendar = CalendarSource()
    private let spotify = Spotify()
    private let claude = ClaudeSource(folder: .applicationSupportDirectory.appending(path: "NerdDeck/claude"))
    private let focus = FocusStore(ring: { NSSound(named: "Glass")?.play() })
    private let macFocus: MacFocus
    private let muteLabel = MuteLabel()
    private var statusItem: NSStatusItem?
    private var timer: Timer?
    private var loginProblem: String?

    override init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let microphones = microphones, calendar = calendar
        let runner = ActionRunner(logDirectory: home.appending(path: "Library/Logs/NerdDeck"), toggleMic: microphones.toggle)
        let store = ConfigStore(folder: home.appending(path: ".config/nerddeck"))
        self.store = store
        let macFocus = MacFocus(shortcuts: { store.config.focusShortcuts })
        self.macFocus = macFocus
        focus.onChange = macFocus.set
        let dashboard = Dashboard(
            isMuted: { microphones.isMuted },
            calendar: { calendar.access },
            spotify: spotify,
            focus: focus,
            focusMinutes: { store.config.focusMinutes },
            claude: claude,
            runner: runner,
            open: { try await runner.open($0, inFront: true) }
        )
        runtime = DeckRuntime(store: store, state: { dashboard.state(now: Date()) }, perform: dashboard.perform)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        statusItem = item

        let timer = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        // Common modes keep the board working while the menu is open.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil
        )
        microphones.onChange = { [weak self] muted in
            self?.muteLabel.show(muted)
            self?.updateIcon()
        }
        muteLabel.show(microphones.isMuted)
        calendar.requestAccess()
        Task { await spotify.askForSong() }
        tick()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(note(connectionText))
        if microphones.isMuted { menu.addItem(note("Microphone muted")) }
        for problem in [runtime.connectionProblem, runtime.configProblem, calendar.problem, runtime.lastFailure, macFocus.problem, loginProblem] {
            if let problem { menu.addItem(note("⚠︎ \(problem)")) }
        }
        menu.addItem(.separator())
        menu.addItem(command("Edit Config", #selector(editConfig)))
        if runtime.state == .released {
            menu.addItem(command("Reconnect", #selector(reconnect)))
        } else {
            menu.addItem(command("Release Board", #selector(releaseBoard)))
        }
        let login = command("Start at Login", #selector(toggleLogin))
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        menu.addItem(.separator())
        menu.addItem(command("Quit NerdDeck", #selector(quit)))
    }

    private var connectionText: String {
        switch runtime.state {
        case .searching: "Looking for the board"
        case .connecting: "Connecting to the board"
        case .connected: "Board connected"
        case .released: "Board released"
        }
    }

    private func note(_ text: String) -> NSMenuItem {
        let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func command(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func updateIcon() {
        if microphones.isMuted {
            let red = NSImage.SymbolConfiguration(paletteColors: [.systemRed])
            statusItem?.button?.image = NSImage(systemSymbolName: "mic.slash.fill", accessibilityDescription: "NerdDeck: microphone muted")?
                .withSymbolConfiguration(red)
            return
        }
        let symbol = runtime.state == .connected ? "square.grid.3x2.fill" : "square.grid.3x2"
        statusItem?.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "NerdDeck: \(connectionText)")
    }

    @objc private func tick() {
        microphones.refresh()
        calendar.refresh(now: Date(), wanted: store.config.calendars)
        focus.refresh(now: Date())
        claude.refresh(now: Date())
        runtime.tick()
        updateIcon()
    }

    @objc private func didWake() {
        runtime.wake()
    }

    @objc private func editConfig() {
        NSWorkspace.shared.open(store.file)
    }

    @objc private func releaseBoard() {
        runtime.release()
        updateIcon()
    }

    @objc private func reconnect() {
        runtime.reconnect()
        updateIcon()
    }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            loginProblem = nil
        } catch {
            loginProblem = "Start at Login did not change: \(error.localizedDescription)"
        }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
