import Foundation

/// 探索页的白鸟社风格版式；raw value 用于持久化。
enum ExploreLayout: String, Codable, CaseIterable, Identifiable {
    case editorial, compactRow, bookCarousel, asymmetricShelf, chart, genreStack, categoryList
    var id: String { rawValue }
    var title: String {
        switch self {
        case .editorial: return "编辑精选"
        case .compactRow: return "紧凑书架"
        case .bookCarousel: return "横向书单"
        case .asymmetricShelf: return "主推书单"
        case .chart: return "热读榜"
        case .genreStack: return "题材分组"
        case .categoryList: return "类型"
        }
    }
    var detail: String {
        switch self {
        case .editorial: return "横滑专题卡：三封面叠放与五封面拼图交替"
        case .compactRow: return "横向滑动的紧凑封面书架"
        case .bookCarousel: return "横向滑动的大封面书单"
        case .asymmetricShelf: return "左侧大封面，右侧每列两张小封面；滑到末尾继续加载"
        case .chart: return "每列三本，横滑浏览连续编号榜单"
        case .genreStack: return "每个分类各有一组横向书架"
        case .categoryList: return "每个分类一行链接，点开才加载书单"
        }
    }
    var symbol: String {
        switch self {
        case .editorial: return "rectangle.inset.filled"
        case .compactRow: return "rectangle.compress.vertical"
        case .bookCarousel: return "rectangle.3.group"
        case .asymmetricShelf: return "rectangle.split.2x2"
        case .chart: return "chart.bar.xaxis"
        case .genreStack: return "square.stack.3d.up"
        case .categoryList: return "list.bullet"
        }
    }
    var usesAllCategories: Bool {
        switch self {
        case .editorial, .genreStack, .categoryList: return true
        case .compactRow, .bookCarousel, .asymmetricShelf, .chart: return false
        }
    }
    var usesSubtitle: Bool {
        switch self {
        case .editorial, .compactRow, .bookCarousel, .asymmetricShelf, .chart: return true
        case .genreStack, .categoryList: return false
        }
    }
    var defaultCount: Int {
        switch self {
        case .editorial, .asymmetricShelf: return 5
        case .compactRow, .bookCarousel, .genreStack: return 8
        case .chart: return 10
        case .categoryList: return 1 // 配置仍保留 count 字段，链接列表不使用它。
        }
    }
    var previewCountRange: ClosedRange<Int>? {
        switch self {
        case .editorial: return 1...5
        case .asymmetricShelf, .categoryList: return nil
        default: return 1...30
        }
    }

    /// 保留已有版式；旧标签式板块有多分类时改成题材分组，避免只剩首分类可见。
    static func normalized(_ raw: String?, categoryCount: Int = 0) -> ExploreLayout {
        guard let raw else { return .editorial }
        if let layout = ExploreLayout(rawValue: raw) { return layout }
        switch raw {
        case "coverGrid": return .compactRow
        case "rankColumns", "newBookRank": return categoryCount > 1 ? .genreStack : .chart
        case "categoryFeed": return categoryCount > 1 ? .genreStack : .bookCarousel
        default: return .editorial  // 旧畅销精选、手动创建的猜你喜欢，以及未知版式
        }
    }

    /// 根据书源分类名选择展示方式，不调用 AI 服务。
    static func suggested(forCategory title: String) -> ExploreLayout {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == "类型" { return .categoryList }
        if ["题材分组", "分类书架", "分组书架"].contains(where: { name.contains($0) }) { return .genreStack }
        if ["主推书单", "主推推荐"].contains(where: { name.contains($0) }) { return .asymmetricShelf }
        if ["榜", "排行", "排名"].contains(where: { name.contains($0) }) { return .chart }
        if ["横向书单", "轮播书单", "新书", "新作"].contains(where: { name.contains($0) }) { return .bookCarousel }
        if ["主编推荐", "精选", "畅销"].contains(where: { name.contains($0) }) { return .editorial }
        return .compactRow
    }
}

/// 一个书源发现分类的引用。板块保存的是分类地址而不是书单，刷新时重新取。
struct ExploreCategory: Codable, Hashable, Identifiable {
    var sourceURL: String
    var url: String
    var title: String

    init(sourceURL: String, url: String, title: String) {
        self.sourceURL = sourceURL
        self.url = url
        self.title = title
    }

    /// 同一地址可能出现在不同书源里，id 必须带上书源地址。
    var id: String { sourceURL + "\u{1F}" + url }
    /// 书单缓存键（与 `DiscoverBlockCache` 用 source+url 的规则一致）。
    var key: String { id }

    var isEmpty: Bool {
        url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 沿用 AnalyzeUrl 的页码占位符、脚本变量或 <第1页,第2页> 选择式，不猜测静态 URL 的页码。
    var supportsPagination: Bool {
        let page = #"\b(?:page|searchPage)\b"#
        if url.contains("{page}") { return true }
        if url.range(of: #"\{\{[^}]*"# + page + #"[^}]*\}\}|<[^<>,]+,[^<>]+>"#,
                     options: .regularExpression) != nil { return true }
        return url.range(of: #"@js:|<js>"#, options: [.caseInsensitive, .regularExpression]) != nil
            && url.range(of: page, options: .regularExpression) != nil
    }

    private enum CodingKeys: String, CodingKey { case sourceURL, url, title }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceURL = (try? c.decode(String.self, forKey: .sourceURL)) ?? ""
        url = (try? c.decode(String.self, forKey: .url)) ?? ""
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
    }
}

/// 一张探索模块的配置，只保存书源分类引用与显示选项。
struct ExploreBoard: Codable, Hashable, Identifiable {
    var id: String
    /// 自定义标题；留空使用默认标题。
    var title: String
    /// 可手动填写的副标题。
    var subtitle: String
    var layout: ExploreLayout
    var categories: [ExploreCategory]
    /// 保存的预览数量。实际显示上限由 previewCount 按当前版式决定。
    var count: Int
    /// 卡片展示用的自定义标签；编辑精选使用首项作眉标。
    var tags: [String]

    init(id: String = UUID().uuidString,
         title: String = "",
         subtitle: String = "",
         layout: ExploreLayout = .editorial,
         categories: [ExploreCategory] = [],
         count: Int? = nil,
         tags: [String] = []) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.layout = layout
        self.categories = categories
        self.count = min(max(count ?? layout.defaultCount, 1), 30)
        self.tags = tags
    }

    var displayTitle: String {
        let custom = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { return custom }
        if layout.usesAllCategories || layout == .chart { return layout.title }
        if let first = visibleCategories.first, !first.title.isEmpty { return first.title }
        return layout.title
    }

    /// 只在支持副标题的版式显示用户填写的文本；隐藏不会删除配置。
    var displaySubtitle: String? {
        guard layout.usesSubtitle else { return nil }
        let custom = subtitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? nil : custom
    }

    /// 实际的封面/条目预览数量（专题卡每个分类最多五个封面）。
    var previewCount: Int {
        guard let range = layout.previewCountRange else { return 0 }
        return min(max(count, range.lowerBound), range.upperBound)
    }

    /// 去掉空地址，保留用户配置的分类顺序。
    var visibleCategories: [ExploreCategory] {
        categories.filter { !$0.isEmpty }
    }

    /// 编辑精选、题材分组和类型列表按顺序展示全部有效分类。
    var displayedCategories: [ExploreCategory] {
        let valid = visibleCategories
        if !layout.usesAllCategories { return Array(valid.prefix(1)) }
        var seen = Set<String>()
        return valid.filter { seen.insert($0.id).inserted }
    }

    /// 首页需要加载书单的分类。类型列表只有链接，点击时再加载目标书单。
    var loadCategories: [ExploreCategory] {
        layout == .categoryList ? [] : displayedCategories
    }

    /// 单分类版式的「更多」目标；多分类版式各自提供入口。
    var moreCategory: ExploreCategory? { layout.usesAllCategories ? nil : displayedCategories.first }

    private enum CodingKeys: String, CodingKey {
        case id, title, subtitle, layout, categories, count, tags
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        subtitle = (try? c.decode(String.self, forKey: .subtitle)) ?? ""
        let decodedCategories = (try? c.decode([ExploreCategory].self, forKey: .categories)) ?? []
        categories = decodedCategories
        layout = ExploreLayout.normalized(try? c.decode(String.self, forKey: .layout),
                                          categoryCount: decodedCategories.filter { !$0.isEmpty }.count)
        let stored = (try? c.decode(Int.self, forKey: .count)) ?? layout.defaultCount
        count = min(max(stored, 1), 30)
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
    }
}

/// 可选首页模板。这里只定义版式和顺序，书源分类由用户逐节绑定。
enum ExploreWhitebirdPreset {
    enum Role: String, CaseIterable, Identifiable {
        case featured, updates, popular, staffPicks, romance, chart, completed, genres, types

        var id: String { rawValue }

        var title: String {
            switch self {
            case .featured: return "精选推荐"
            case .updates: return "连载更新"
            case .popular: return "热门必读"
            case .staffPicks: return "编辑精选与口碑佳作"
            case .romance: return "心动恋爱与纯爱佳作"
            case .chart: return "全站热读榜"
            case .completed: return "全卷完结"
            case .genres: return "按题材探索畅销漫画"
            case .types: return "类型"
            }
        }

        /// 固定栏目文案，不是书源返回的简介。
        var subtitle: String {
            switch self {
            case .updates: return "近期最新连载话与单行本更新"
            case .popular: return "探索当前最受欢迎的人气佳作"
            case .staffPicks: return "分镜叙事与读者口碑俱佳的代表作"
            case .romance: return "校园纯爱、宫廷罗曼史与人气耽美百合精选"
            case .chart: return "近期高人气漫画热度排行"
            case .completed: return "已完结长篇经典，从第一卷一口气读到大结局"
            case .featured, .genres, .types: return ""
            }
        }

        var layout: ExploreLayout {
            switch self {
            case .featured: return .editorial
            case .updates, .staffPicks: return .compactRow
            case .popular, .completed: return .bookCarousel
            case .romance: return .asymmetricShelf
            case .chart: return .chart
            case .genres: return .genreStack
            case .types: return .categoryList
            }
        }
    }

    /// 空绑定跳过；不改动现有板块，也不补造书源分类或书目。
    static func boards(bindings: [Role: [ExploreCategory]]) -> [ExploreBoard] {
        Role.allCases.compactMap { role in
            var seen = Set<String>()
            let valid = (bindings[role] ?? []).filter { !$0.isEmpty && seen.insert($0.id).inserted }
            let categories = role.layout.usesAllCategories ? valid : Array(valid.prefix(1))
            guard !categories.isEmpty else { return nil }
            let count: Int? = switch role {
            case .romance: 13
            case .chart: 24
            default: nil
            }
            return ExploreBoard(title: role.title, subtitle: role.subtitle, layout: role.layout,
                                categories: categories, count: count)
        }
    }
}

/// 板块配置的落盘：UserDefaults 里一段 JSON，顺序即页面顺序。
enum ExploreBoardStore {
    static let defaultsKey = "explore.boards.v1"

    static func load(from defaults: UserDefaults = .standard) -> [ExploreBoard] {
        guard let data = defaults.data(forKey: defaultsKey) else { return [] }
        guard let boards = try? JSONDecoder().decode([ExploreBoard].self, from: data) else { return [] }
        return migratedBoards(boards)
    }

    private static func migratedBoards(_ boards: [ExploreBoard]) -> [ExploreBoard] {
        // 只按旧自动推荐模块的固定 ID 过滤，不影响用户手动创建的模块。
        return uniqueIDs(boards.filter { $0.id != "ai-for-you" && $0.id != "ai-explore-picks" })
    }

    /// 修掉重复 id：同一个 id 的第二张起换成新 UUID。
    static func uniqueIDs(_ boards: [ExploreBoard]) -> [ExploreBoard] {
        var seen = Set<String>()
        var result: [ExploreBoard] = []
        result.reserveCapacity(boards.count)
        for var board in boards {
            if seen.contains(board.id) { board.id = UUID().uuidString }
            seen.insert(board.id)
            result.append(board)
        }
        return result
    }

    static func save(_ boards: [ExploreBoard], to defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(boards) else { return }
        defaults.set(data, forKey: defaultsKey)
    }

    /// 把剪贴板/文件里的配置读进来：接受整段 `[...]`，也接受 `{"boards":[...]}`。
    static func decode(json: String) -> [ExploreBoard]? {
        let text = json.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = text.data(using: .utf8) else { return nil }
        let decoder = JSONDecoder()
        if let boards = try? decoder.decode([ExploreBoard].self, from: data) {
            return migratedBoards(boards)
        }
        guard let file = try? decoder.decode(ExploreBoardFile.self, from: data) else { return nil }
        return migratedBoards(file.boards)
    }
}

/// 配置文件外层包装：`{"boards":[...]}`。
private struct ExploreBoardFile: Codable {
    var boards: [ExploreBoard]
}

/// 探索页的文本整理：分类字数、标签、元信息行。
enum ExploreFormat {
    /// 书源里的字数可能是 "204万字"、"2040000"、"2040千字" 等，统一成一行能读的文本。
    static func wordCount(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        // 纯数字：按字换算成 万字。
        if text.allSatisfy({ $0.isNumber }), let value = Int(text) {
            if value >= 10_000 {
                let wan = Double(value) / 10_000
                return wan >= 100 ? "\(Int(wan.rounded()))万字"
                    : String(format: "%.1f万字", wan).replacingOccurrences(of: ".0万字", with: "万字")
            }
            return "\(value)字"
        }
        return text
    }

    /// "都市异能 · 204万字"；其中之一缺失时不留下孤零零的点。
    static func metaLine(kind: String?, wordCount raw: String?) -> String? {
        let kindText = (kind ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let countText = wordCount(raw)
        let parts = [kindText, countText].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// 用户输入的标签："求生游戏, 悬疑流，游戏异界" → ["求生游戏", "悬疑流", "游戏异界"]。
    static func tags(_ raw: String) -> [String] {
        raw.split(whereSeparator: { ",，、|/".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func tagText(_ tags: [String]) -> String {
        tags.joined(separator: "、")
    }
}
