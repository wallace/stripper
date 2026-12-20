import Testing
@testable import StripperCore

struct ImportedRulesTests {
    let cleaner = URLCleaner()

    @Test func stripsImportedEverySiteParameters() {
        let r = cleaner.clean("https://example.com/post?id=7&gad_source=1&srsltid=abc&cjevent=x")
        #expect(r?.cleaned == "https://example.com/post?id=7")
    }

    @Test func stripsImportedSiteParametersOnlyOnThatSite() {
        #expect(cleaner.clean("https://www.temu.com/goods.html?goods_id=1&_bg_fs=1")?.cleaned
                == "https://www.temu.com/goods.html?goods_id=1")
        #expect(cleaner.clean("https://example.com/goods.html?goods_id=1&_bg_fs=1") == nil)
    }

    @Test(arguments: ["amazon.com", "amazon.de", "amazon.co.jp"])
    func stripsNewAmazonTrackers(_ domain: String) {
        let r = cleaner.clean("https://www.\(domain)/dp/B00X?psc=1&ascsubtag=a&spIA=b&refRID=c&dchild=1")
        #expect(r?.cleaned == "https://www.\(domain)/dp/B00X?psc=1")
    }

    @Test func keepsAmazonSearchAndVariantParameters() {
        let url = "https://www.amazon.com/s?k=tea&keywords=tea&rnid=123&qualifier=x&th=1"
        #expect(cleaner.clean(url) == nil)
    }

    @Test func curatedRulesStillApply() {
        #expect(TrackingRules.default.shouldStrip(parameter: "utm_source", host: "example.com"))
        #expect(TrackingRules.default.shouldStrip(parameter: "tag", host: "www.amazon.fr"))
        #expect(!TrackingRules.default.shouldStrip(parameter: "q", host: "example.com"))
    }
}
