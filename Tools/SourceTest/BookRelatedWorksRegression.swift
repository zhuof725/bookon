import Foundation

enum BookRelatedWorksRegression {
    static func run(_ check: (Bool, String) -> Void) throws {
        let source = try JSONDecoder().decode(BookSource.self, from: Data(#"""
        {
          "bookSourceUrl": "https://related.invalid",
          "bookSourceName": "Related works fixture",
          "ruleSearch": {"bookList": "@css:.search-result"},
          "ruleBookInfo": {
            "init": "@css:#detail", "name": "@css:h1@text||@css:h2@text",
            "relatedWorks": {
              "list": "@css:.work", "name": "@css:a@text", "bookUrl": "@css:a@href",
              "kind": "@css:.kind@text", "coverUrl": "@css:img@src", "note": "@css:.note@text"
            }
          }
        }
        """#.utf8))
        let responseURL = "https://related.invalid/series/main"
        let book = Book(bookUrl: "https://related.invalid/book/main", name: "", origin: source.bookSourceUrl)
        let body = """
        <meta property="og:novel:author" content="Original author">
        <div class="work"><a href="/outside">Outside init</a></div>
        <div id="detail">
          <h2>Original work</h2>
          <div class="work"><a href="  adaptation  ">  Adaptation  </a><span class="kind">Comic</span>
            <span class="note">Official adaptation</span><span class="author">Must not infer</span>
            <img src=" //images.related.invalid/art.jpg "></div>
          <div class="work"><a href="https://related.invalid/series/adaptation#preview">Duplicate</a></div>
          <div class="work"><a href="/book/main">Saved self</a></div>
          <div class="work"><a href="#details">Redirected self</a></div>
          <div class="work"><a href="/blank-name"> </a></div>
          <div class="work"><a href=" ">Blank URL</a></div>
          <div class="work"><a href="javascript:void(0)">Unsupported scheme</a></div>
          <div class="work"><a href="/api/info,{&quot;method&quot;:&quot;POST&quot;,&quot;body&quot;:&quot;id=2&quot;}">Sequel</a></div>
        </div>
        """
        func detail(_ source: BookSource, _ body: String, book: Book) -> Book {
            WebBook.parseBookInfo(source: source, book: book, body: body, url: responseURL,
                                  context: RuleContext(source: source, book: book))
        }
        let parsed = detail(source, body, book: book)
        let works = parsed.relatedWorks ?? []
        check(parsed.name == "Original work" && parsed.author == "Original author" && parsed.tocUrl == book.bookUrl,
              "Related works retain rule and metadata fallbacks for the main book")
        check(works.map(\.name) == ["Adaptation", "Sequel"], "Related works stay in rule order; skip duplicates, self links and invalid rows")
        check(works.first?.id == "https://related.invalid/series/adaptation" &&
              works.first?.coverUrl == "https://images.related.invalid/art.jpg", "Resolve relative detail URLs and protocol-relative covers")
        check(works.last?.bookUrl == #"https://related.invalid/api/info,{"method":"POST","body":"id=2"}"#,
              "Related work URLs preserve Legado request options")
        check(works.first?.note == "Official adaptation" && works.first?.author == nil,
              "Only configured fields populate related works")
        let target = works.first?.asBook(origin: source.bookSourceUrl, originName: source.bookSourceName)
        check(target?.origin == source.bookSourceUrl && target?.originName == source.bookSourceName &&
              target?.kind == "Comic" && target?.author == "" && target?.relatedWorks == nil,
              "Related Book uses the same source without inheriting its parent's metadata")

        var unconfigured = source
        unconfigured.ruleBookInfo?.relatedWorks = nil
        check(detail(unconfigured, body, book: parsed).relatedWorks == nil, "Legacy sources do not infer or retain related works")
        var missingURL = source
        missingURL.ruleBookInfo?.relatedWorks?.bookUrl = nil
        check(detail(missingURL, body, book: parsed).relatedWorks == nil, "Missing URL rule does not fall back to a page URL")
        check(detail(source, "<div id='detail'><h2>No works</h2></div>", book: parsed).relatedWorks == nil,
              "No matching work nodes yields nil")
        let search = WebBook.parseBookList(source: source, body: body, baseUrl: responseURL, rule: source.ruleSearch!)
        check(search.first?.name == "Original work" && search.first?.relatedWorks == nil, "Search still falls back to details without loading related works")

        let rows = (1...15).map { "<div class='work'><a href='/book/\($0)'>Work \($0)</a></div>" }.joined()
        let capped = detail(source, "<div id='detail'>\(rows)</div>", book: book)
        check(capped.relatedWorks?.count == 12 && capped.relatedWorks?.last?.name == "Work 12", "Cap related works at 12 in source order")

        let encoder = JSONEncoder(), decoder = JSONDecoder()
        let legacy = try encoder.encode(book)
        check(!String(decoding: legacy, as: UTF8.self).contains("relatedWorks"), "Nil related works are omitted in saved books")
        let restoredLegacy = try decoder.decode(Book.self, from: legacy)
        let restored = try decoder.decode(Book.self, from: encoder.encode(parsed))
        check(restoredLegacy.relatedWorks == nil && restored == parsed, "Legacy and related-work books decode with synthesized Codable")
    }
}
