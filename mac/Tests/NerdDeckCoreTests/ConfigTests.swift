import Foundation
import Testing
@testable import NerdDeckCore

private func config(buttons: String) -> Data {
    Data(#"{"buttons":[\#(buttons)]}"#.utf8)
}

private func message(for json: Data) -> String? {
    do {
        _ = try parseConfig(json)
        return nil
    } catch {
        return (error as? ConfigError)?.message
    }
}

@Test func parsesTheExampleFromTheDesign() throws {
    let json = Data(#"""
    {
      "buttons": [
        { "label": "Mic", "action": { "type": "toggle-mic" } },
        { "label": "Spotify", "action": { "type": "spotify" } },
        { "label": "Focus", "action": { "type": "focus" } },
        { "label": "Confetti", "action": { "type": "link", "url": "raycast://confetti" } }
      ],
      "focusMinutes": 25,
      "calendars": []
    }
    """#.utf8)
    #expect(try parseConfig(json) == DeckConfig(buttons: [
        ButtonConfig(label: "Mic", action: .toggleMic),
        ButtonConfig(label: "Spotify", action: .spotify),
        ButtonConfig(label: "Focus", action: .focus),
        ButtonConfig(label: "Confetti", action: .link(URL(string: "raycast://confetti")!)),
    ], focusMinutes: 25, calendars: []))
}

@Test func theEarlierActionsStillWork() throws {
    let buttons = try parseConfig(config(buttons: #"""
      {"label":"Slack","color":"b91c1c","action":{"type":"app","name":"Slack"}},
      {"label":"Deploy","action":{"type":"script","path":"~/bin/deploy.sh"},"confirm":true},
      {"label":"Shot","action":{"type":"shortcut","keys":"cmd+shift+4"}}
    """#)).buttons
    let combo = try #require(KeyCombo("cmd+shift+4"))
    #expect(buttons == [
        ButtonConfig(label: "Slack", color: "B91C1C", action: .app(name: "Slack")),
        ButtonConfig(label: "Deploy", action: .script(path: "~/bin/deploy.sh"), confirm: true),
        ButtonConfig(label: "Shot", action: .shortcut(combo)),
    ])
}

@Test func theOtherSettingsAreOptional() throws {
    let plain = try parseConfig(config(buttons: ""))
    #expect(plain.focusMinutes == 25 && plain.calendars.isEmpty && plain.buttons.isEmpty)
    let full = try parseConfig(Data(#"{"buttons":[],"focusMinutes":50,"calendars":["Work"]}"#.utf8))
    #expect(full.focusMinutes == 50 && full.calendars == ["Work"])
}

@Test func theLayoutAndThemeAreChosenByName() throws {
    let plain = try parseConfig(config(buttons: ""))
    #expect(plain.layout == .today && plain.theme == .midnight)
    let chosen = try parseConfig(Data(#"{"buttons":[],"layout":"big CLOCK","theme":"ocean"}"#.utf8))
    #expect(chosen.layout == .bigClock && chosen.theme == .ocean)
}

@Test func reportsUnknownDesigns() {
    #expect(message(for: Data(#"{"buttons":[],"layout":"Huge"}"#.utf8))
        == #"There is no layout "Huge". Choose Today, Side rail, Big clock, Meeting first, Big buttons or Split."#)
    #expect(message(for: Data(#"{"buttons":[],"theme":"Pink"}"#.utf8))
        == #"There is no theme "Pink". Choose Midnight, Paper, Amber, Mono or Ocean."#)
    #expect(message(for: Data(#"{"buttons":[],"theme":5}"#.utf8)) == "The config has the wrong kind of value at theme.")
}

@Test(arguments: [0, 181, -5])
func reportsFocusMinutesOutOfRange(minutes: Int) {
    #expect(message(for: Data(#"{"buttons":[],"focusMinutes":\#(minutes)}"#.utf8))
        == #""focusMinutes" must be from 1 to 180."#)
}

@Test func reportsTooManyButtons() {
    let button = #"{"label":"A","action":{"type":"toggle-mic"}}"#
    let json = config(buttons: Array(repeating: button, count: 5).joined(separator: ","))
    #expect(message(for: json) == "There are 5 buttons; the most is 4.")
}

@Test(arguments: [
    (#"{"label":"Slack","action":{"type":"foo"}}"#, #"Button "Slack" has an unknown action type "foo"."#),
    (#"{"label":"Shot","action":{"type":"shortcut","keys":"cmd+banana"}}"#, #"Button "Shot" has an unknown shortcut "cmd+banana"."#),
    (#"{"label":"Mic","color":"red","action":{"type":"toggle-mic"}}"#, #"Button "Mic" needs a color like "4A154B"."#),
    (#"{"label":"Slack","action":{"type":"app"}}"#, #"Button "Slack" needs a "name" in its action."#),
    (#"{"label":"Go","action":{"type":"script"}}"#, #"Button "Go" needs a "path" in its action."#),
    (#"{"label":"Shot","action":{"type":"shortcut"}}"#, #"Button "Shot" needs a "keys" in its action."#),
    (#"{"label":"Go","action":{"type":"link"}}"#, #"Button "Go" needs a "url" in its action."#),
    (#"{"label":"Go","action":{"type":"link","url":"example.com"}}"#, #"Button "Go" needs a full link, like "https://example.com"."#),
    (#"{"label":"Slack"}"#, #"Button "Slack" needs an action."#),
    (#"{"action":{"type":"toggle-mic"}}"#, #"Button 1 needs a label."#),
])
func reportsWhatIsWrongWithAButton(button: String, expected: String) {
    #expect(message(for: config(buttons: button)) == expected)
}

@Test func reportsBrokenJSON() {
    #expect(message(for: Data(#"{"buttons":["#.utf8)) == "The config is not valid JSON.")
}

@Test func reportsAValueOfTheWrongKind() {
    #expect(message(for: config(buttons: #"{"label":5,"action":{"type":"toggle-mic"}}"#))
        == "The config has the wrong kind of value at buttons[0].label.")
}

@Test func readsShortcuts() {
    #expect(KeyCombo("cmd+shift+4") == KeyCombo("Shift + Cmd + 4"))
    #expect(KeyCombo("cmd+shift+4") != KeyCombo("cmd+4"))
    #expect(KeyCombo("f5")?.keyCode == 96)
    #expect(KeyCombo("cmd+a")?.keyCode == 0)
    #expect(KeyCombo("cmd+a")?.modifiers == [.command])
    #expect(KeyCombo("ctrl+opt+space")?.modifiers == [.control, .option])
    #expect(KeyCombo("cmd") == nil)
    #expect(KeyCombo("a+b") == nil)
    #expect(KeyCombo("") == nil)
}

@Test func explainsMissingButtons() {
    #expect(message(for: Data("{}".utf8)) == #"The config needs "buttons"."#)
}

@Test func theFocusShortcutsAreOptionalButComeInPairs() throws {
    #expect(try parseConfig(config(buttons: "")).focusShortcuts == nil)
    let both = Data(#"{"buttons":[],"focusShortcuts":{"on":"Quiet","off":"Loud"}}"#.utf8)
    #expect(try parseConfig(both).focusShortcuts == FocusShortcuts(on: "Quiet", off: "Loud"))
    for part in [#"{}"#, #"{"on":"Quiet"}"#, #"{"on":"Quiet","off":" "}"#] {
        #expect(message(for: Data(#"{"buttons":[],"focusShortcuts":\#(part)}"#.utf8))
            == #""focusShortcuts" needs the names of two shortcuts, "on" and "off"."#)
    }
}
