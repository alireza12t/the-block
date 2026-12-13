import AuctionKit
import SwiftUI

/// The inventory list. `mode` says what a tap does (see `LotListMode`).
struct InventoryView: View {
    let mode: LotListMode
    /// Search text, filters, segment and sort. Owned by the shell, so they outlive a switch between
    /// tabs and split view.
    @Binding var query: InventoryQuery
    @Binding var showFilters: Bool

    @Environment(AuctionStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.displayScale) private var displayScale
    @AppStorage(BrowsingView.storageKey) private var browsingView = BrowsingView.comfortable

    @State private var listWidth: CGFloat = 0
    @State private var photoReloadToken = 0
    @State private var prefetcher = Prefetcher()
    @State private var refreshFailed = false
    @State private var resultsCache = InventoryResultsCache()
    /// True for a moment after the first load lands, so the top rows fade in one after another.
    @State private var justLoaded = false
    /// Failed first loads in a row, for the wait before the next automatic try.
    @State private var failedLoads = 0
    @FocusState private var searchFocused: Bool

    var body: some View {
        content
            .navigationTitle("Inventory")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { bigTextToolbar }
            .offlineBanner(isOnline: store.isOnline, since: store.offlineSince)
            .onChange(of: store.isOnline) { _, online in
                // Photos that failed while offline try again when the connection is back.
                if online { photoReloadToken += 1 }
            }
            .sheet(isPresented: $showFilters) { filterSheet }
            .onChange(of: store.loadState) { old, new in
                switch new {
                case .failed: failedLoads += 1
                case .loaded:
                    failedLoads = 0
                    if old == .loading { justLoaded = true }
                case .loading: break
                }
            }
            .task(id: justLoaded) {
                guard justLoaded else { return }
                try? await Task.sleep(for: .seconds(1))
                justLoaded = false
            }
            .background { findShortcut }
    }

    private static let segmentOrder: [AuctionPhase] = [.live, .upcoming, .ended]

    private var layout: RowLayout { .resolve(browsingView, dynamicType: dynamicType) }

    // MARK: States

    @ViewBuilder private var content: some View {
        switch store.loadState {
        case .loading:
            loadingList
        case .failed(let error):
            LoadFailedView(error: error, failures: max(failedLoads, 1), retriesByItself: !LaunchConfiguration.current.noAutoRetry) {
                await store.retry()
            }
        case .loaded:
            loadedList
        }
    }

    private var loadingList: some View {
        InventorySkeleton(layout: layout, photoSize: layout.photoSize(listWidth: listWidth))
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { listWidth = $0 }
    }

    private var loadedList: some View {
        let results = self.results
        let pinsHeader = !dynamicType.isAccessibilitySize
        return Group {
            if results.shown.isEmpty {
                let empty = EmptyResultsView(
                    query: query,
                    counts: results.counts,
                    showSegment: { query.phase = $0 },
                    clear: clearSearchAndFilters
                )
                // A scroll view, so pull to refresh works on an empty list too.
                ScrollView {
                    if !pinsHeader { header(results) }
                    empty.containerRelativeFrame(.vertical) { height, _ in height * 0.7 }
                }
                .background(BlockColor.background)
            } else {
                list(results)
            }
        }
        // At the big text sizes the controls are tall, so they scroll away with the rows.
        .safeAreaInset(edge: .top, spacing: 0) { if pinsHeader { header(results) } }
        .searchable(text: $query.searchText, placement: searchPlacement, prompt: "Make, model, VIN or lot")
        .searchFocused($searchFocused)
        .refreshable {
            await store.refresh()
            refreshFailed = store.refreshError != nil
        }
    }

    private var searchPlacement: SearchFieldPlacement {
        #if os(iOS)
        .navigationBarDrawer(displayMode: .automatic)
        #else
        .automatic
        #endif
    }

    // MARK: The list

    private func list(_ results: InventoryResults) -> some View {
        LotList(mode: mode, width: $listWidth, accessibilityID: "inventory.list") { listContent(results) }
            .id(query.phase)
    }

    @ViewBuilder private func listContent(_ results: InventoryResults) -> some View {
        if dynamicType.isAccessibilitySize {
            header(results)
                .listRowInsets(EdgeInsets())
                .listRowBackground(BlockColor.background)
                .listRowSeparator(.hidden)
        }
        rows(results)
    }

    private func rows(_ results: InventoryResults) -> some View {
        let photoSize = layout.photoSize(listWidth: listWidth)
        return ForEach(results.shown) { vehicle in
            LotListRow(mode: mode, vehicle: vehicle, layout: layout, photoSize: photoSize, reloadToken: photoReloadToken)
                .modifier(LoadedRowFade(row: results.indexByID[vehicle.id] ?? .max, isActive: justLoaded))
                .onAppear { prefetch(after: vehicle, in: results, size: photoSize) }
        }
    }

    private func prefetch(after vehicle: Vehicle, in results: InventoryResults, size: CGSize?) {
        guard let size, let index = results.indexByID[vehicle.id] else { return }
        let urls = PrefetchPlan.urls(after: index, in: results.shown)
        prefetcher.prefetch(urls, size: PixelSize(points: size, scale: displayScale))
    }

    // MARK: Results

    /// Reads only what decides which lots show and in what order, never the 200 lot states, so a
    /// bid on one lot redraws that row and not the list. Prices are read only by the price sorts.
    private var results: InventoryResults {
        let facts = store.listFacts
        let prices = query.sort.usesPrice ? store.listPrices : nil
        let key = InventoryResultsCache.Key(query: query, factsRevision: facts.revision, pricesRevision: prices?.revision)
        return resultsCache.results(for: key) {
            InventoryResults(vehicles: store.vehicles, facts: facts.byID, prices: prices?.byID, query: query)
        }
    }

    private var bodyStyles: [String] {
        let counts = Dictionary(grouping: store.vehicles, by: \.bodyStyle).mapValues(\.count)
        return counts.keys.sorted { counts[$0]! != counts[$1]! ? counts[$0]! > counts[$1]! : $0 < $1 }
    }

    private func clearSearchAndFilters() {
        query.searchText = ""
        query.bodyStyles = []
        query.cleanTitleOnly = false
        query.hasBuyNow = false
        query.reserveMetOrNone = false
    }

    // MARK: Header

    private func header(_ results: InventoryResults) -> some View {
        VStack(spacing: 0) {
            if let notice = store.notice {
                NoticeBanner(text: notice) { store.dismissNotice() }
            }
            RefreshFailedNotice(isShown: $refreshFailed, isOnline: store.isOnline)
            VStack(alignment: .leading, spacing: 8) {
                segments(results)
                controls
                if query.activeFilterCount > 0 { activeFilters }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(BlockColor.background)
            .overlay(alignment: .bottom) { BlockColor.hairline.frame(height: 1) }
        }
    }

    @ViewBuilder private func segments(_ results: InventoryResults) -> some View {
        let selection = Binding(get: { query.phase ?? .live }, set: { query.phase = $0 })
        let picker = Picker("Auction status", selection: selection) {
            ForEach(Self.segmentOrder, id: \.self) { phase in
                Text("\(phase.title) \(results.count(phase))")
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityLabel("\(phase.title), \(results.count(phase)) vehicles")
                    .tag(phase)
            }
        }
        .labelsHidden()
        // Four words in a segment don't fit at the big text sizes, so they become a menu.
        if dynamicType.isAccessibilitySize {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private var filtersLabel: String {
        query.activeFilterCount > 0 ? "Filters · \(query.activeFilterCount)" : "Filters"
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort", selection: $query.sort) {
                ForEach(InventoryQuery.SortOrder.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            Label(query.sort.title, systemImage: "arrow.up.arrow.down")
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(BlockColor.accent)
                .frame(minHeight: 44)
        }
        .accessibilityLabel("Sort by \(query.sort.title)")
    }

    /// Filters on the left, sort on the right. At the big text sizes they move to the toolbar as
    /// icons, so the list isn't pushed off the screen.
    @ViewBuilder private var controls: some View {
        if !dynamicType.isAccessibilitySize {
            HStack {
                Button { showFilters = true } label: {
                    Label(filtersLabel, systemImage: "line.3.horizontal.decrease")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.bordered)
                .tint(BlockColor.accent)
                .frame(minHeight: 44)
                Spacer(minLength: 8)
                sortMenu
            }
        }
    }

    @ToolbarContentBuilder private var bigTextToolbar: some ToolbarContent {
        if dynamicType.isAccessibilitySize {
            ToolbarItemGroup(placement: .secondaryAction) {
                Button(filtersLabel, systemImage: "line.3.horizontal.decrease") { showFilters = true }
                Picker("Sort by", selection: $query.sort) {
                    ForEach(InventoryQuery.SortOrder.allCases) { Text($0.title).tag($0) }
                }
            }
        }
    }

    private var activeFilters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(query.bodyStyles.sorted(), id: \.self) { style in
                    chip(FilterSheet.display(style)) { query.bodyStyles.remove(style) }
                }
                if query.cleanTitleOnly { chip("Clean title") { query.cleanTitleOnly = false } }
                if query.hasBuyNow { chip("Buy now") { query.hasBuyNow = false } }
                if query.reserveMetOrNone { chip("Reserve met or none") { query.reserveMetOrNone = false } }
            }
        }
    }

    private func chip(_ title: String, remove: @escaping () -> Void) -> some View {
        Button(action: remove) {
            Label(title, systemImage: "xmark")
                .labelStyle(.titleAndIcon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(BlockColor.accent)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(BlockColor.accent.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) filter")
        .accessibilityHint("Removes this filter")
    }

    // MARK: Filter sheet

    private var filterSheet: some View {
        let results = self.results
        return FilterSheet(
            query: $query,
            bodyStyles: bodyStyles,
            countWith: { variant in
                var counted = variant
                counted.phase = query.phase
                return self.count(counted)
            },
            resultCount: results.shown.count
        )
    }

    private func count(_ query: InventoryQuery) -> Int {
        InventoryResults(vehicles: store.vehicles, facts: store.listFacts.byID, prices: nil, query: query).shown.count
    }

    // MARK: Keyboard

    /// Command-F puts the cursor in search. A zero-size button carries the shortcut on iPad keyboards and the Mac.
    private var findShortcut: some View {
        Button("Find") { searchFocused = true }
            .keyboardShortcut("f", modifiers: .command)
            .frame(width: 0, height: 0)
            .opacity(0)
            .accessibilityHidden(true)
    }
}

/// Remembers which photos were already asked for, so scrolling doesn't start the same loads again.
/// A photo that failed is forgotten, so the next row appearing asks for it again.
@MainActor
final class Prefetcher {
    private var requested: Set<ImagePipeline.Key> = []

    func prefetch(_ urls: [URL], size: PixelSize) {
        let fresh = urls.map { ImagePipeline.Key(url: $0, size: size) }.filter { requested.insert($0).inserted }
        guard !fresh.isEmpty else { return }
        Task(priority: .utility) {
            for key in fresh {
                do {
                    _ = try await ImagePipeline.shared.image(for: key.url, size: key.size)
                } catch {
                    requested.remove(key)
                }
            }
        }
    }
}
