import Foundation

/// 探索版式、旧数据迁移和模块存储的离线回归。
enum ExploreBoardRegression {
    static func run(_ check: (Bool, String) -> Void) throws {
        let layouts: [ExploreLayout] = [.editorial, .compactRow, .bookCarousel, .asymmetricShelf, .chart, .genreStack, .categoryList]
        check(ExploreLayout.allCases == layouts, "探索：保留六种旧版式并增加类型列表")
        check(layouts.map(\.rawValue) == ["editorial", "compactRow", "bookCarousel", "asymmetricShelf", "chart", "genreStack", "categoryList"],
              "探索：已存版式的 raw value 不变")
        for layout in layouts {
            check(ExploreLayout.normalized(layout.rawValue) == layout, "探索：保留已有版式 \(layout.rawValue)")
        }

        let oldLayouts: [(String, ExploreLayout)] = [
            ("bestseller", .editorial), ("coverGrid", .compactRow), ("rankColumns", .chart),
            ("newBookRank", .chart), ("categoryFeed", .bookCarousel), ("forYou", .editorial)
        ]
        for (raw, layout) in oldLayouts {
            check(ExploreLayout(rawValue: raw) == nil, "探索：旧版式 \(raw) 不再可选")
            check(ExploreLayout.normalized(raw, categoryCount: 1) == layout, "探索：旧版式 \(raw) 可迁移")
        }
        check(ExploreLayout.normalized(nil) == .editorial, "探索：缺失版式回退到编辑精选")
        check(ExploreLayout.normalized("unknown") == .editorial, "探索：未知版式回退到编辑精选")

        let suggestions: [(String, ExploreLayout)] = [
            ("编辑精选", .editorial), ("轻小说", .compactRow), ("横向书单", .bookCarousel),
            ("主推书单", .asymmetricShelf), ("新书榜", .chart), ("题材分组", .genreStack), ("类型", .categoryList)
        ]
        for (name, layout) in suggestions {
            check(ExploreLayout.suggested(forCategory: name) == layout, "探索：分类 \(name) 匹配新版式")
        }

        let first = ExploreCategory(sourceURL: "https://s.invalid", url: "/first", title: "穿越榜")
        let second = ExploreCategory(sourceURL: "https://second.invalid", url: "/second", title: "系统流榜")
        let empty = ExploreCategory(sourceURL: "https://s.invalid", url: "  ", title: "无效分类")
        let categories = [first, second]
        var board = ExploreBoard(id: "custom", layout: .compactRow, categories: categories, count: 10)
        check(board.displayTitle == first.title, "探索：横向书架默认使用首分类标题")
        board.title = "  我的书架  "
        check(board.displayTitle == "我的书架", "探索：自定义标题去首尾空白")
        for layout in layouts {
            let configured = ExploreBoard(subtitle: "  手写副标题  ", layout: layout, categories: [empty, first, second], count: 11)
            let multi = [.editorial, .genreStack, .categoryList].contains(layout)
            let subtitled = ![.genreStack, .categoryList].contains(layout)
            let displayed = multi ? categories : [first]
            check(layout.usesAllCategories == multi && configured.displayedCategories == displayed,
                  "探索：\(layout.rawValue) 展示的有效分类及顺序")
            check(configured.loadCategories == (layout == .categoryList ? [] : displayed),
                  "探索：\(layout.rawValue) 的预加载分类；类型列表只显示链接")
            check(configured.moreCategory == (multi ? nil : first), "探索：\(layout.rawValue) 的模块级更多入口")
            check(layout.usesSubtitle == subtitled && configured.displaySubtitle == (subtitled ? "手写副标题" : nil),
                  "探索：\(layout.rawValue) 的手动副标题支持")
            check(configured.subtitle == "  手写副标题  " && configured.categories == [empty, first, second],
                  "探索：\(layout.rawValue) 的显示策略不改原始配置")
            let previewCount = layout == .editorial ? 5 : (layout.previewCountRange == nil ? 0 : 11)
            check(configured.count == 11 && configured.previewCount == previewCount,
                  "探索：\(layout.rawValue) 的预览限制不改原始数量")
        }
        let grouped = ExploreBoard(layout: .genreStack, categories: [empty, first, second])
        check(grouped.displayTitle == "题材分组" && grouped.previewCount == 8, "探索：分组使用版式标题和每组默认预览数量")
        check(ExploreBoard(layout: .editorial).previewCount == 5, "探索：专题卡的默认预览为五个封面")
        check(ExploreBoard().displaySubtitle == nil && ExploreBoard(subtitle: "  ").displaySubtitle == nil,
              "探索：未填写副标题时不代填文案")
        let types = ExploreBoard(id: "types", subtitle: "原有副标题", layout: .categoryList, categories: [second, first], count: 12)
        check(types.displayTitle == "类型" && types.displayedCategories == [second, first] && types.loadCategories.isEmpty,
              "探索：类型列表有独立标题、保留链接顺序，不预取书单")
        check(ExploreBoard(layout: .categoryList, categories: [empty]).displayedCategories.isEmpty,
              "探索：类型列表不显示空地址")
        let repeated = ExploreBoard(layout: .editorial, categories: [second, first, second])
        check(repeated.displayedCategories == [second, first] && repeated.categories.count == 3,
              "探索：专题渲染去重但不更改原配置")

        let encoded = try JSONEncoder().encode([board, grouped, types])
        let decoded = try JSONDecoder().decode([ExploreBoard].self, from: encoded)
        check(decoded == [board, grouped, types], "探索：新配置编解码往返一致，包括隐藏的手动字段")

        // 有多个已选分类的旧标签式板块改用题材分组，不能悄悄丢掉其余分类。
        let legacy = """
        [{"id":"old","layout":"rankColumns","title":"用户的榜单","subtitle":"手写副标题","count":99,"tags":["奇幻"],"categories":[
          {"sourceURL":"https://s.invalid","url":"/first","title":"穿越榜"},
          {"sourceURL":"https://second.invalid","url":"/second","title":"系统流榜"}
        ]}]
        """
        let migrated = try JSONDecoder().decode([ExploreBoard].self, from: Data(legacy.utf8)).first
        check(migrated?.layout == .genreStack && migrated?.displayedCategories == categories,
              "探索：旧多分类模块迁移后保留所有书源与分类顺序")
        check(migrated?.id == "old" && migrated?.title == "用户的榜单" && migrated?.subtitle == "手写副标题"
              && migrated?.tags == ["奇幻"] && migrated?.count == 30, "探索：迁移保留手动配置并限制显示数量")
        let missing = try JSONDecoder().decode(ExploreBoard.self, from: Data("{}".utf8))
        check(missing.layout == .editorial && missing.count == 5 && missing.categories.isEmpty && missing.tags.isEmpty,
              "探索：缺失配置字段使用新版默认值")

        let oldEditorial = try JSONDecoder().decode(
            ExploreBoard.self, from: Data(#"{"id":"picked","layout":"editorial","count":6,"tags":["手写眉标"]}"#.utf8)
        )
        check(oldEditorial.id == "picked" && oldEditorial.count == 6 && oldEditorial.previewCount == 5
              && oldEditorial.tags == ["手写眉标"], "探索：旧专题的数量和手写眉标保留，显示限制为五个封面")

        preset(first: first, second: second, empty: empty, check: check)
        pagination(check: check)

        let suite = "explore.regression.\(UUID().uuidString)"
        if let defaults = UserDefaults(suiteName: suite) {
            defer { defaults.removePersistentDomain(forName: suite) }
            let autoPicks = ExploreBoard(id: "ai-explore-picks", categories: [first])
            let aiForYou = ExploreBoard(id: "ai-for-you")
            let manualEmpty = ExploreBoard(id: "manual-empty", title: "为你推荐")
            ExploreBoardStore.save([autoPicks, board, aiForYou, manualEmpty], to: defaults)
            check(ExploreBoardStore.load(from: defaults) == [board, manualEmpty],
                  "探索：只移除旧自动 AI 模块，保留同名手动模块和顺序")

            let duplicateA = ExploreBoard(id: "same", title: "甲")
            let duplicateB = ExploreBoard(id: "same", title: "乙")
            ExploreBoardStore.save([duplicateA, duplicateB], to: defaults)
            let fixed = ExploreBoardStore.load(from: defaults)
            check(fixed.count == 2 && fixed.first?.id == "same" && fixed.first?.id != fixed.last?.id,
                  "探索：读取时修正重复 ID")
            check(fixed.map(\.title) == ["甲", "乙"], "探索：修正重复 ID 不影响顺序")
        } else {
            check(false, "探索：临时 UserDefaults 可用")
        }
        let oldWrapped = #"{"boards":[{"id":"ai-for-you","layout":"forYou"},{"id":"manual","layout":"editorial"}]}"#
        check(ExploreBoardStore.decode(json: oldWrapped)?.map(\.id) == ["manual"],
              "探索：导入旧配置时也跳过自动 AI 模块")
        check(ExploreBoardStore.decode(json: "{\"boards\":[]}")?.isEmpty == true, "探索：支持配置包装格式")
        check(ExploreBoardStore.decode(json: "not json") == nil, "探索：坏 JSON 不崩溃")

        check(ExploreFormat.wordCount("2040000") == "204万字", "探索：纯数字字数换算")
        check(ExploreFormat.wordCount("8500") == "8500字", "探索：不足万字按字显示")
        check(ExploreFormat.wordCount("204万字") == "204万字", "探索：带单位的字数原样显示")
        check(ExploreFormat.wordCount("  ") == nil, "探索：空字数")
        check(ExploreFormat.metaLine(kind: "都市异能", wordCount: "204万字") == "都市异能 · 204万字", "探索：元信息行")
        check(ExploreFormat.metaLine(kind: "  ", wordCount: nil) == nil, "探索：没有元信息不显示空点")
        check(ExploreFormat.tags("求生游戏, 悬疑流，游戏异界、多女主") == ["求生游戏", "悬疑流", "游戏异界", "多女主"],
              "探索：手动标签分隔符")
        check(ExploreFormat.tagText(["悬疑流", "多女主"]) == "悬疑流、多女主", "探索：手动标签回写")
    }

    private static func pagination(check: (Bool, String) -> Void) {
        func supports(_ url: String) -> Bool {
            ExploreCategory(sourceURL: "https://source.invalid", url: url, title: "分页").supportsPagination
        }
        check(ExploreLayout.asymmetricShelf.previewCountRange == nil, "探索主推：编辑器不再限制预览数量")
        check(["/list?p={{page}}", "/list/{page}", "/list/{{ page + 1 }}", "/list/<1,2,3>",
               "@js:'/list?p='+page", #"/list,{"method":"POST","body":"p={{page}}"}"#].allSatisfy(supports),
              "探索分页识别模板、脚本、选项正文和页码选择式")
        check(!supports("/list?page=1") && !supports("/list?key={{key}}") && !supports("@js:'/list'"),
              "探索分页不猜测固定地址的页码")
        func book(_ index: Int) -> Book {
            Book(bookUrl: "https://source.invalid/book/\(index)", name: "书 \(index)", origin: "https://source.invalid")
        }
        let first = (1...37).map(book)
        var pages = ExploreBookPages(firstPage: first + [book(1)], supportsPagination: true)
        check(pages.books == first && pages.nextPage == 2, "探索主推：首屏保留全部结果并去重")
        let later = (38...72).map(book)
        pages.append([book(1)] + later + [book(38)])
        check(pages.books == first + later && pages.nextPage == 3, "探索主推：续页按源顺序追加，跨页和页内去重")
        pages.append(later)
        check(pages.nextPage == nil && pages.books.count == 72, "探索主推：源重复整页时停止，不循环请求")
        pages.append([book(73)])
        check(pages.books.count == 72, "探索主推：末页后忽略之后到达的结果")
        pages = ExploreBookPages(firstPage: first, supportsPagination: true)
        pages.append([])
        check(pages.nextPage == nil, "探索主推：空页结束")
        check(ExploreBookPages(firstPage: [], supportsPagination: true).nextPage == nil,
              "探索主推：首屏无结果时不尝试第二页")
        check(ExploreBookPages(firstPage: first, supportsPagination: false).books == first
              && ExploreBookPages(firstPage: first, supportsPagination: false).nextPage == nil,
              "探索主推：不分页的书源仍完整显示首屏")
    }

    private static func preset(first: ExploreCategory, second: ExploreCategory, empty: ExploreCategory,
                               check: (Bool, String) -> Void) {
        typealias Role = ExploreWhitebirdPreset.Role
        let bindings = Dictionary(uniqueKeysWithValues: Role.allCases.reversed().map { ($0, [empty, second, first, second]) })
        let full = ExploreWhitebirdPreset.boards(bindings: bindings)
        check(full.map(\.title) == ["精选推荐", "连载更新", "热门必读", "编辑精选与口碑佳作", "心动恋爱与纯爱佳作",
                                   "全站热读榜", "全卷完结", "按题材探索畅销漫画", "类型"],
              "探索模板：严格保留九节首页顺序")
        check(full.map(\.layout) == [.editorial, .compactRow, .bookCarousel, .compactRow, .asymmetricShelf,
                                    .chart, .bookCarousel, .genreStack, .categoryList],
              "探索模板：每个命名板块使用指定版式")
        check(full.map(\.categories) == [[second, first], [second], [second], [second], [second], [second],
                                         [second], [second, first], [second, first]],
              "探索模板：仅使用所绑分类，保留顺序，去除空地址和重复引用")
        check(full.map(\.subtitle) == Role.allCases.map(\.subtitle) && full.allSatisfy { $0.tags.isEmpty },
              "探索模板：保留固定栏目副标题，不编造书目标签")
        check(full.map(\.count) == [5, 8, 8, 8, 13, 24, 8, 8, 1],
              "探索模板：榜单与不对称书架保留横滑预览数量")
        check(Set(full.map(\.id)).count == full.count
              && Set(full.map(\.id)).isDisjoint(with: ExploreWhitebirdPreset.boards(bindings: bindings).map(\.id)),
              "探索模板：每次追加生成新 ID")
        let partial = ExploreWhitebirdPreset.boards(bindings: [.types: [first], .chart: [empty], .updates: [second]])
        check(partial.map(\.layout) == [.compactRow, .categoryList]
              && partial.map(\.categories) == [[second], [first]] && partial.last?.loadCategories == [],
              "探索模板：跳过未绑定及无效板块，类型列表不预加载")
        check(ExploreWhitebirdPreset.boards(bindings: [:]).isEmpty, "探索模板：未绑定时不生成默认内容")
    }
}
