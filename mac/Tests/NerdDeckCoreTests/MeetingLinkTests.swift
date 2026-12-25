import Foundation
import Testing
@testable import NerdDeckCore

@Test(arguments: [
    "https://meet.google.com/abc-defg-hij",
    "https://meet.google.com/abc-defg-hij?authuser=0",
    "https://us02web.zoom.us/j/123?pwd=x",
    "https://zoom.us/my/sam",
    "https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0?context=%7b%22Tid%22%3a%221%22%7d",
    "https://teams.microsoft.com/meet/123?p=x",
    "https://teams.live.com/meet/123",
    "https://acme.webex.com/meet/sam",
    "https://acme.webex.com/acme/j.php?MTID=m1",
])
func callLinksAreAccepted(link: String) {
    #expect(meetingLink(in: [link])?.absoluteString == link)
    #expect(meetingLink(in: ["Join here: \(link).\nSee you"])?.absoluteString == link)
    #expect(meetingLink(in: ["(\(link))"])?.absoluteString == link)
    #expect(meetingLink(in: ["<p><a href=\"\(link)\">Join</a></p>"])?.absoluteString == link)
}

@Test(arguments: [
    "http://zoom.us/j/1",
    "https://zoom.us.evil.com/j/1",
    "https://evilzoom.us/j/1",
    "https://user@zoom.us/j/1",
    "https://zoom.us@evil.com/j/1",
    "https://evil.com\\@zoom.us/j/1",
    "https://zoom.us:8443/j/1",
    "https://zoom.us/u/abc",
    "https://zoom.us",
    "https://meet.google.com/",
    "https://help.webex.com/article",
    "https://example.com/https://zoom.us/j/1",
    "zoommtg://zoom.us/join?confno=1",
    "Room 4",
    "",
])
func otherLinksAreRefused(text: String) {
    #expect(meetingLink(in: [text]) == nil)
}

@Test func theFirstTextWithAGoodLinkWins() {
    #expect(meetingLink(in: ["", "https://example.com and https://zoom.us/j/1", "https://zoom.us/j/2"])?.absoluteString
        == "https://zoom.us/j/1")
}

@Test func linksInHTMLNotesAreUnescaped() {
    #expect(meetingLink(in: [#"<a href="https://zoom.us/j/1?a=b&amp;pwd=x">"#])?.absoluteString == "https://zoom.us/j/1?a=b&pwd=x")
}
