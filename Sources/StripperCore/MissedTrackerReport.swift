import Foundation

/// Builds the links behind "Report a Missed Tracker…": a pre-filled GitHub issue
/// form and a pre-filled email. Nothing is sent by the app; these only open the
/// user's browser or mail app, where they can edit or discard the report.
public struct MissedTrackerReport: Sendable {
    public static let issueFormURL = URL(string: "https://github.com/silkyapps/link-stripper/issues/new")!
    public static let emailAddress = "hello@silkyapps.com"

    /// The web link to report, if the text is a single http(s) URL.
    public let link: String?
    public let appVersion: String

    public init(clipboardText: String?, appVersion: String) {
        if let text = clipboardText, URLCleaner.validatedComponents(from: text) != nil {
            link = text.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            link = nil
        }
        self.appVersion = appVersion
    }

    /// The GitHub issue form (`.github/ISSUE_TEMPLATE/missed-tracker.yml`) with
    /// its `link` and `version` fields filled in.
    public var githubURL: URL {
        var c = URLComponents(url: Self.issueFormURL, resolvingAgainstBaseURL: false)!
        var items = [
            URLQueryItem(name: "template", value: "missed-tracker.yml"),
            URLQueryItem(name: "version", value: appVersion),
        ]
        if let link { items.append(URLQueryItem(name: "link", value: link)) }
        c.queryItems = items
        return c.url!
    }

    /// A `mailto:` link to Silky Apps with the same details in the body.
    public var emailURL: URL {
        let body = """
            Link that still has tracking in it:
            \(link ?? "(paste the link here)")

            Which part is the tracker (if you know):


            Link Stripper \(appVersion)
            """
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = Self.emailAddress
        c.queryItems = [
            URLQueryItem(name: "subject", value: "Missed tracker"),
            URLQueryItem(name: "body", value: body),
        ]
        // URLComponents leaves "+" alone, which mail apps read as a space.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url!
    }
}
