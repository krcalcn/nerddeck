import Foundation

/// The first link to a video call, looking through the texts in order.
/// Other people write invites, so anything that is not clearly a call is ignored.
public func meetingLink(in texts: [String]) -> URL? {
    for text in texts {
        let plain = text.replacingOccurrences(of: "&amp;", with: "&")
        for match in plain.matches(of: /https:\/\/[^\s<>"'\\()\[\]{}]+/.ignoresCase()) {
            var link = String(match.output)
            while let last = link.last, ".,;:!?".contains(last) { link.removeLast() }
            if let url = URL(string: link), isCall(url) { return url }
        }
    }
    return nil
}

private func isCall(_ url: URL) -> Bool {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
          parts.scheme?.lowercased() == "https", parts.user == nil, parts.password == nil, parts.port == nil,
          let host = parts.host?.lowercased()
    else { return false }
    let path = parts.path
    if host == "meet.google.com" {
        return path.wholeMatch(of: /\/([a-z]{3}-[a-z]{4}-[a-z]{3}|lookup\/[^\/]+)/) != nil
    }
    if host == "zoom.us" || host.hasSuffix(".zoom.us") {
        return path.prefixMatch(of: /\/(j|my|s|w|wc)\/./) != nil
    }
    if host == "teams.microsoft.com" || host == "teams.live.com" {
        return path.prefixMatch(of: /\/(l\/meetup-join|meet)\/./) != nil
    }
    if host.hasSuffix(".webex.com") {
        return path.contains(/^\/(meet|join|wbxmjs)\/.|\/j\.php$|\/meeting\/./)
    }
    return false
}
