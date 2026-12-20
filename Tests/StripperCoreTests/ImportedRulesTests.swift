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

    // Reviewed 2026-12-20: tracking removed, parameters that do real work kept.

    @Test func googleKeepsRedirectAndSearchParameters() {
        let r = cleaner.clean("https://www.google.com/url?q=https://example.com&sa=D&usg=AOv&cd=1&pcampaignid=x&esrc=s")
        #expect(r?.cleaned == "https://www.google.com/url?q=https://example.com&sa=D&usg=AOv&cd=1")
    }

    @Test func facebookKeepsPageIdentifiers() {
        let r = cleaner.clean("https://www.facebook.com/profile.php?id=4&pageid=9&eid=ARx&comment_tracking=y")
        #expect(r?.cleaned == "https://www.facebook.com/profile.php?id=4&pageid=9")
    }

    @Test func bilibiliKeepsUserIdsAndCallbacks() {
        let r = cleaner.clean("https://www.bilibili.com/video/BV1?mid=7&callback=x&spm_id_from=333&vd_source=abc")
        #expect(r?.cleaned == "https://www.bilibili.com/video/BV1?mid=7&callback=x")
    }

    @Test func keepsGiftArticleTokens() {
        #expect(cleaner.clean("https://www.hs.fi/a/123?share=abc") == nil)
        #expect(cleaner.clean("https://www.thetimes.co.uk/article/x?shareToken=abc") == nil)
    }

    @Test func keepsFiltersRegionsAndDownloads() {
        #expect(cleaner.clean("https://s.taobao.com/search?q=tea&price=10-20") == nil)
        #expect(cleaner.clean("https://ya.ru/search?text=tea&lr=213") == nil)
        #expect(cleaner.clean("https://www.mozilla.org/firefox/download/?platform=mac") == nil)
    }

    @Test func stripsReviewedSiteTrackers() {
        #expect(cleaner.clean("https://www.nytimes.com/2026/12/20/a.html?smid=url-share")?.cleaned
                == "https://www.nytimes.com/2026/12/20/a.html")
        #expect(cleaner.clean("https://www.theguardian.com/world/x?CMP=share_btn_url")?.cleaned
                == "https://www.theguardian.com/world/x")
        #expect(cleaner.clean("https://www.tiktok.com/@a/video/1?share_app_name=x&_d=y")?.cleaned
                == "https://www.tiktok.com/@a/video/1")
    }
}
