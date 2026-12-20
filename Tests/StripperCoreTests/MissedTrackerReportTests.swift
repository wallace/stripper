import Foundation
import Testing
@testable import StripperCore

struct MissedTrackerReportTests {
    let link = "https://example.com/blah?_utm=sdf&id=12&utm=sdd"

    private func query(_ url: URL) -> [String: String] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    @Test func prefillsTheGitHubIssueForm() {
        let r = MissedTrackerReport(clipboardText: "  \(link)\n", appVersion: "1.0")
        #expect(r.githubURL.host == "github.com")
        #expect(r.githubURL.path == "/silkyapps/link-stripper/issues/new")
        let q = query(r.githubURL)
        #expect(q["template"] == "missed-tracker.yml")
        #expect(q["link"] == link)
        #expect(q["version"] == "1.0")
    }

    @Test func leavesTheLinkOutWhenTheClipboardIsNotALink() {
        for text in ["hello world", "mailto:a@b.c", "see https://example.com", nil] {
            let r = MissedTrackerReport(clipboardText: text, appVersion: "1.0")
            #expect(r.link == nil)
            #expect(query(r.githubURL)["link"] == nil)
            #expect(r.emailURL.absoluteString.contains("paste%20the%20link%20here"))
        }
    }

    @Test func emailCarriesTheLinkIntact() {
        let r = MissedTrackerReport(clipboardText: "https://example.com/?a=1+2&b=c", appVersion: "1.0")
        #expect(r.emailURL.scheme == "mailto")
        #expect(r.emailURL.absoluteString.hasPrefix("mailto:hello@silkyapps.com?"))
        let body = query(r.emailURL)["body"] ?? ""
        #expect(body.contains("https://example.com/?a=1+2&b=c"))
        #expect(query(r.emailURL)["subject"] == "Missed tracker")
    }
}
