import Photos
import SwiftUI
import UIKit

struct OrganizerView: View {
    @EnvironmentObject private var library: PhotoLibraryStore
    let scope: MediaScope
    @Binding var ambientTone: AmbientTone

    @AppStorage("organizer.mediaFilter") private var mediaFilterRaw = OrganizerMediaFilter.all.rawValue
    @AppStorage("organizer.sortOrder") private var sortOrderRaw = OrganizerSortOrder.newest.rawValue
    @AppStorage("organizer.displayRange") private var displayRangeRaw = OrganizerDisplayRange.all.rawValue

    @State private var currentIndex = 0
    @State private var dragOffset: CGSize = .zero
    @State private var dragAxis: DragAxis?
    @State private var lastAction: LastLibraryAction?
    @State private var toastText: String?
    @State private var isWorking = false
    @State private var showDetails = true
    @State private var showError = false
    @State private var showFilter = false
    @State private var hasRestoredProgress = false
    @State private var activeProgressIdentifier: String?
    @State private var cachedAssets: [PHAsset] = []
    @State private var progressSaveTask: Task<Void, Never>?

    private let progressStorageKey = "organizer.unreviewedProgress.v1"

    private enum DragAxis {
        case horizontal
        case vertical
    }

    private var assets: [PHAsset] {
        cachedAssets
    }

    private func rebuildAssets() {
        var values = library.allAssets

        switch scope {
        case .all:
            values = values.filter { mediaFilter.matches($0) }
        case .videos:
            values = values.filter { $0.mediaType == .video }
        }

        if displayRange == .unreviewed {
            values = values.filter { !library.reviewedIDs.contains($0.localIdentifier) }
        }

        switch sortOrder {
        case .newest:
            break
        case .oldest:
            values.reverse()
        case .random:
            values.sort {
                let firstValue = stableRandomOrderValue(for: $0.localIdentifier)
                let secondValue = stableRandomOrderValue(for: $1.localIdentifier)
                if firstValue == secondValue {
                    return $0.localIdentifier < $1.localIdentifier
                }
                return firstValue < secondValue
            }
        }

        cachedAssets = values
    }

    private var currentAsset: PHAsset? {
        guard assets.indices.contains(currentIndex) else { return assets.last }
        return assets[currentIndex]
    }

    private var mediaFilter: OrganizerMediaFilter {
        OrganizerMediaFilter(rawValue: mediaFilterRaw) ?? .all
    }

    private var sortOrder: OrganizerSortOrder {
        OrganizerSortOrder(rawValue: sortOrderRaw) ?? .newest
    }

    private var displayRange: OrganizerDisplayRange {
        OrganizerDisplayRange(rawValue: displayRangeRaw) ?? .all
    }

    private var mediaFilterBinding: Binding<OrganizerMediaFilter> {
        Binding(
            get: { mediaFilter },
            set: { mediaFilterRaw = $0.rawValue }
        )
    }

    private var sortOrderBinding: Binding<OrganizerSortOrder> {
        Binding(
            get: { sortOrder },
            set: { sortOrderRaw = $0.rawValue }
        )
    }

    private var displayRangeBinding: Binding<OrganizerDisplayRange> {
        Binding(
            get: { displayRange },
            set: { displayRangeRaw = $0.rawValue }
        )
    }

    private var filterSignature: String {
        "\(scope)-\(mediaFilterRaw)-\(sortOrderRaw)-\(displayRangeRaw)"
    }

    private var progressIdentifier: String {
        let scopeValue = scope == .all ? "all" : "videos"
        let mediaValue = scope == .all ? mediaFilterRaw : OrganizerMediaFilter.videos.rawValue
        return "\(scopeValue)|\(mediaValue)|\(sortOrderRaw)"
    }

    private var filterSummary: String {
        let mediaTitle: String
        switch scope {
        case .all:
            mediaTitle = mediaFilter == .all ? "全部照片与视频" : mediaFilter.title
        case .videos:
            mediaTitle = "视频"
        }

        return displayRange == .unreviewed ? "未整理 · \(mediaTitle)" : mediaTitle
    }

    var body: some View {
        Group {
            if !library.canReadLibrary {
                PermissionView(status: library.authorizationStatus, requestAccess: handleAccess)
            } else if library.isLoading && assets.isEmpty {
                ProgressView("正在读取相册…")
                    .tint(Palette.orange)
                    .foregroundStyle(Palette.oat)
            } else if library.allAssets.isEmpty {
                emptyState
            } else {
                organizer
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .top) {
            if let toastText {
                toast(text: toastText)
                    .padding(.top, 62)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .alert("操作未完成", isPresented: $showError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(library.errorMessage ?? "请稍后再试。")
        }
        .sheet(isPresented: $showFilter) {
            OrganizerFilterSheet(
                mediaFilter: mediaFilterBinding,
                sortOrder: sortOrderBinding,
                displayRange: displayRangeBinding,
                showsMediaTypes: scope == .all,
                resultCount: assets.count
            )
            .presentationDetents([.height(scope == .all ? 515 : 370)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(32)
        }
        .onAppear {
            rebuildAssets()
            restoreProgress()
            preheatNearbyAssets()
        }
        .onDisappear {
            saveProgress(immediately: true)
        }
        .onChange(of: assets.count) { _, count in
            if !hasRestoredProgress, count > 0 {
                restoreProgress()
            } else {
                currentIndex = min(currentIndex, max(0, count - 1))
                saveProgress()
            }
            preheatNearbyAssets()
        }
        .onChange(of: currentIndex) { _, _ in
            saveProgress()
            preheatNearbyAssets()
        }
        .onChange(of: library.libraryRevision) { _, _ in
            rebuildAssets()
        }
        .onChange(of: library.reviewedIDs) { _, _ in
            if displayRange == .unreviewed {
                rebuildAssets()
            }
        }
        .onChange(of: filterSignature) { _, _ in
            dragOffset = .zero
            hasRestoredProgress = false
            activeProgressIdentifier = nil
            rebuildAssets()
            restoreProgress()
            preheatNearbyAssets()
        }
    }

    private var organizer: some View {
        VStack(spacing: 14) {
            header

            if let asset = currentAsset {
                mediaCard(asset)
                    .id(asset.localIdentifier)
            } else {
                filteredEmptyState
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 3) {
                Button {
                    showFilter = true
                } label: {
                    HStack(spacing: 9) {
                        Text(sortOrder.title)
                            .font(.system(size: 29, weight: .bold, design: .rounded))
                        Image(systemName: "line.3.horizontal.decrease")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 25, height: 25)
                            .background(Palette.orange.opacity(0.2), in: Circle())
                            .foregroundStyle(Palette.orange)
                    }
                    .foregroundStyle(Palette.oat)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开照片筛选")

                HStack(spacing: 6) {
                    Text(filterSummary)
                    Text("·")
                    Text(assets.isEmpty ? "0 项" : "\(min(currentIndex + 1, assets.count))/\(assets.count)")
                }
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.oat.opacity(0.58))
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 5) {
                Label("右滑收藏", systemImage: "arrow.right")
                Label("左滑待删", systemImage: "arrow.left")
            }
            .font(.system(size: 11, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.orange)
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(Palette.deepCocoa.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    private func mediaCard(_ asset: PHAsset) -> some View {
        GeometryReader { proxy in
            let cardHeight = proxy.size.height

            ZStack {
                swipeFeedback

                VStack(spacing: 0) {
                    ZStack {
                        if asset.mediaType == .video {
                            AssetVideoView(asset: asset, onToneChange: updateTone)
                        } else {
                            AssetImageView(asset: asset, contentMode: .fit, onToneChange: updateTone)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.deepCocoa)
                    .clipShape(UnevenRoundedRectangle(
                        topLeadingRadius: 28,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 28
                    ))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            showDetails.toggle()
                        }
                    }

                    if showDetails {
                        detailPanel(asset)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .background(Palette.deepCocoa.opacity(0.92), in: RoundedRectangle(cornerRadius: 28))
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .overlay {
                    RoundedRectangle(cornerRadius: 28)
                        .stroke(Palette.oat.opacity(0.13), lineWidth: 1)
                }
                .rotationEffect(.degrees(Double(dragOffset.width / 34)))
                .offset(dragOffset)
                .scaleEffect(isWorking ? 0.98 : 1)
                .gesture(dragGesture)
                .accessibilityHint("上下滑动切换，左滑加入待删除，右滑收藏")
            }
            .frame(height: cardHeight)
        }
    }

    private var swipeFeedback: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 28)
                .fill(dragOffset.width >= 0 ? Palette.ochre.opacity(0.9) : Palette.terracotta.opacity(0.92))

            HStack {
                if dragOffset.width > 0 {
                    Label("收藏", systemImage: "heart.fill")
                        .transition(.opacity)
                    Spacer()
                } else if dragOffset.width < 0 {
                    Spacer()
                    Label("待删除", systemImage: "trash.fill")
                        .transition(.opacity)
                }
            }
            .font(.system(size: 20, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.deepCocoa)
            .padding(28)
        }
        .opacity(min(1, abs(dragOffset.width) / 90))
    }

    private func detailPanel(_ asset: PHAsset) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(asset.relativeDate)
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.oat)
                Text(asset.displayDate)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.oat.opacity(0.62))
            }

            Spacer(minLength: 4)

            Text(asset.detailText)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(Palette.oat.opacity(0.56))
                .lineLimit(1)

            if lastAction != nil {
                Button {
                    undoLastAction()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Palette.orange)
                        .frame(width: 42, height: 42)
                        .background(Palette.cocoa, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("撤销上一步")
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                if dragAxis == nil {
                    let x = abs(value.translation.width)
                    let y = abs(value.translation.height)
                    guard max(x, y) > 7 else { return }
                    dragAxis = x > y ? .horizontal : .vertical
                }

                switch dragAxis {
                case .horizontal:
                    dragOffset = CGSize(width: value.translation.width, height: value.translation.height * 0.08)
                case .vertical:
                    dragOffset = CGSize(width: 0, height: value.translation.height)
                case nil:
                    break
                }
            }
            .onEnded { value in
                let axis = dragAxis
                dragAxis = nil

                switch axis {
                case .horizontal where value.translation.width < -92:
                    sendToPending()
                case .horizontal where value.translation.width > 92:
                    favorite()
                case .vertical where value.translation.height < -72:
                    move(by: 1)
                case .vertical where value.translation.height > 72:
                    move(by: -1)
                default:
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.72)) {
                        dragOffset = .zero
                    }
                }
            }
    }

    private func sendToPending() {
        guard let asset = currentAsset, !isWorking else { return }
        isWorking = true
        let identifier = asset.localIdentifier
        let wasPending = library.pendingDeletionIDs.contains(identifier)
        let wasReviewed = library.isReviewed(asset)
        withAnimation(.easeIn(duration: 0.22)) {
            dragOffset = CGSize(width: -560, height: 10)
        }
        library.addToPending(asset)
        lastAction = .pending(
            localIdentifier: identifier,
            wasPending: wasPending,
            wasReviewed: wasReviewed
        )
        showToast("已加入待删除")
        haptic(.warning)
        advanceAfterAction()
    }

    private func favorite() {
        guard let asset = currentAsset, !isWorking else { return }
        isWorking = true
        let previous = asset.isFavorite
        let identifier = asset.localIdentifier
        let wasReviewed = library.isReviewed(asset)
        withAnimation(.easeIn(duration: 0.22)) {
            dragOffset = CGSize(width: 560, height: 10)
        }
        haptic(.success)

        Task {
            do {
                try await library.setFavorite(asset, value: true)
                lastAction = .favorite(
                    localIdentifier: identifier,
                    previousValue: previous,
                    wasReviewed: wasReviewed
                )
                showToast(previous ? "已是系统收藏" : "已加入系统收藏")
                advanceAfterAction()
            } catch {
                isWorking = false
                resetCard()
                showError = true
            }
        }
    }

    private func undoLastAction() {
        guard let lastAction else { return }
        self.lastAction = nil

        switch lastAction {
        case .pending(let identifier, let wasPending, let wasReviewed):
            if !wasPending {
                library.removeFromPending(localIdentifier: identifier)
            }
            if !wasReviewed {
                library.unmarkReviewed(localIdentifier: identifier)
            }
            showToast("已撤销待删除")
        case .favorite(let identifier, let previousValue, let wasReviewed):
            guard let asset = library.allAssets.first(where: { $0.localIdentifier == identifier }) else { return }
            Task {
                do {
                    try await library.setFavorite(asset, value: previousValue)
                    if !wasReviewed {
                        library.unmarkReviewed(localIdentifier: identifier)
                    }
                    showToast("已撤销收藏")
                } catch {
                    showError = true
                }
            }
        }
    }

    private func move(by delta: Int) {
        let destination = min(max(currentIndex + delta, 0), assets.count - 1)
        guard destination != currentIndex else {
            resetCard()
            haptic(.warning)
            return
        }

        withAnimation(.easeIn(duration: 0.16)) {
            dragOffset.height = delta > 0 ? -520 : 520
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            currentIndex = destination
            dragOffset = CGSize(width: 0, height: delta > 0 ? 60 : -60)
            withAnimation(.spring(response: 0.36, dampingFraction: 0.8)) {
                dragOffset = .zero
            }
        }
    }

    private func restoreProgress() {
        guard !assets.isEmpty else { return }

        if displayRange == .all {
            currentIndex = 0
            hasRestoredProgress = true
            activeProgressIdentifier = nil
            return
        }

        let storedProgress = UserDefaults.standard.dictionary(forKey: progressStorageKey) as? [String: String]
        if let identifier = storedProgress?[progressIdentifier],
           let restoredIndex = assets.firstIndex(where: { $0.localIdentifier == identifier }) {
            currentIndex = restoredIndex
        } else {
            currentIndex = 0
        }
        hasRestoredProgress = true
        activeProgressIdentifier = progressIdentifier
        saveProgress()
    }

    private func saveProgress(immediately: Bool = false) {
        guard hasRestoredProgress,
              activeProgressIdentifier == progressIdentifier,
              displayRange == .unreviewed,
              let identifier = currentAsset?.localIdentifier else {
            return
        }

        progressSaveTask?.cancel()
        let itemKey = progressIdentifier

        if immediately {
            persistProgress(identifier: identifier, itemKey: itemKey)
            return
        }

        progressSaveTask = Task {
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            persistProgress(identifier: identifier, itemKey: itemKey)
        }
    }

    private func persistProgress(identifier: String, itemKey: String) {
        var storedProgress = UserDefaults.standard.dictionary(forKey: progressStorageKey) as? [String: String] ?? [:]
        storedProgress[itemKey] = identifier
        UserDefaults.standard.set(storedProgress, forKey: progressStorageKey)
    }

    private func preheatNearbyAssets() {
        guard !assets.isEmpty else { return }
        let safeIndex = min(currentIndex, assets.count - 1)
        let lowerBound = max(0, safeIndex - 2)
        let upperBound = min(assets.count - 1, safeIndex + 4)
        let nearbyAssets = Array(assets[lowerBound...upperBound])
        let scale = UIScreen.main.scale
        let screenSize = UIScreen.main.bounds.size
        library.preheatImages(
            for: nearbyAssets,
            targetSize: CGSize(width: screenSize.width * scale, height: screenSize.height * scale)
        )
    }

    private func stableRandomOrderValue(for identifier: String) -> UInt64 {
        identifier.utf8.reduce(14_695_981_039_346_656_037) { hash, byte in
            (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
    }

    private func advanceAfterAction() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.23) {
            if displayRange == .unreviewed {
                currentIndex = min(currentIndex, max(0, assets.count - 1))
            } else {
                currentIndex = assets.isEmpty ? 0 : (currentIndex + 1) % assets.count
            }
            dragOffset = .zero
            isWorking = false
            saveProgress()
        }
    }

    private func resetCard() {
        withAnimation(.spring(response: 0.34, dampingFraction: 0.76)) {
            dragOffset = .zero
        }
    }

    private func updateTone(_ tone: AmbientTone) {
        withAnimation(.easeInOut(duration: 0.65)) {
            ambientTone = tone
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
            toastText = text
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) {
            guard toastText == text else { return }
            withAnimation(.easeOut(duration: 0.2)) {
                toastText = nil
            }
        }
    }

    private func toast(text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(Palette.deepCocoa)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(Palette.oat, in: Capsule())
            .shadow(color: Palette.deepCocoa.opacity(0.28), radius: 14, y: 7)
    }

    private func haptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    private func handleAccess() {
        if library.authorizationStatus == .denied || library.authorizationStatus == .restricted {
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        } else {
            Task { await library.requestAccess() }
        }
    }

    private var filteredEmptyState: some View {
        OrganicCard {
            VStack(spacing: 15) {
                Image(systemName: displayRange == .unreviewed ? "checkmark.circle.fill" : "line.3.horizontal.decrease.circle.fill")
                    .font(.system(size: 42, weight: .medium))
                    .foregroundStyle(displayRange == .unreviewed ? Palette.sage : Palette.orange)

                Text(displayRange == .unreviewed ? "这些项目都整理完了" : "没有符合条件的项目")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.oat)

                Text(displayRange == .unreviewed
                     ? "可以切换到“全部”继续查看。"
                     : "可以调整媒体类型或显示范围。")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.oat.opacity(0.6))

                Button("调整筛选") {
                    showFilter = true
                }
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.deepCocoa)
                .padding(.horizontal, 22)
                .padding(.vertical, 11)
                .background(Palette.orange, in: Capsule())
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(28)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: scope == .videos ? "video.slash.fill" : "photo.on.rectangle.angled")
                .font(.system(size: 42, weight: .medium))
                .foregroundStyle(Palette.orange)
            Text(scope == .videos ? "相册里还没有视频" : "相册里还没有照片")
                .font(.system(size: 21, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.oat)
        }
    }
}

private struct OrganizerFilterSheet: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var mediaFilter: OrganizerMediaFilter
    @Binding var sortOrder: OrganizerSortOrder
    @Binding var displayRange: OrganizerDisplayRange

    let showsMediaTypes: Bool
    let resultCount: Int

    private let mediaColumns = [
        GridItem(.flexible(), spacing: 9),
        GridItem(.flexible(), spacing: 9),
        GridItem(.flexible(), spacing: 9)
    ]

    private let sortColumns = [
        GridItem(.flexible(), spacing: 9),
        GridItem(.flexible(), spacing: 9),
        GridItem(.flexible(), spacing: 9)
    ]

    private let rangeColumns = [
        GridItem(.flexible(), spacing: 9),
        GridItem(.flexible(), spacing: 9)
    ]

    var body: some View {
        ZStack {
            AlbumBackdrop(tone: .cocoa)

            ScrollView {
                VStack(spacing: 22) {
                    header

                    if showsMediaTypes {
                        filterSection(title: "媒体类型") {
                            LazyVGrid(columns: mediaColumns, spacing: 9) {
                                ForEach(OrganizerMediaFilter.allCases) { option in
                                    filterChip(
                                        title: option.title,
                                        icon: option.icon,
                                        isSelected: mediaFilter == option
                                    ) {
                                        withAnimation(.easeInOut(duration: 0.24)) {
                                            mediaFilter = option
                                        }
                                    }
                                }
                            }
                        }
                    }

                    filterSection(title: "顺序") {
                        LazyVGrid(columns: sortColumns, spacing: 9) {
                            ForEach(OrganizerSortOrder.allCases) { option in
                                filterChip(
                                    title: option.title,
                                    icon: option.icon,
                                    isSelected: sortOrder == option
                                ) {
                                    withAnimation(.easeInOut(duration: 0.24)) {
                                        sortOrder = option
                                    }
                                }
                            }
                        }
                    }

                    filterSection(title: "显示范围") {
                        LazyVGrid(columns: rangeColumns, spacing: 9) {
                            ForEach(OrganizerDisplayRange.allCases) { option in
                                filterChip(
                                    title: option.title,
                                    icon: option.icon,
                                    isSelected: displayRange == option
                                ) {
                                    withAnimation(.easeInOut(duration: 0.24)) {
                                        displayRange = option
                                    }
                                }
                            }
                        }
                    }

                    Text("\(resultCount) 个项目符合当前条件")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.oat.opacity(0.56))
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 22)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var header: some View {
        ZStack {
            Text("照片筛选")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.oat)

            HStack {
                Spacer()
                Button("完成") {
                    dismiss()
                }
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.orange)
                .padding(.horizontal, 15)
                .padding(.vertical, 9)
                .background(Palette.orange.opacity(0.13), in: Capsule())
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 10)
    }

    private func filterSection<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.oat.opacity(0.56))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func filterChip(
        title: String,
        icon: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(isSelected ? Palette.deepCocoa : Palette.oat)
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(
                    isSelected ? Palette.orange : Palette.cocoa.opacity(0.72),
                    in: RoundedRectangle(cornerRadius: 13)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 13)
                        .stroke(
                            isSelected ? Palette.orange : Palette.clay.opacity(0.34),
                            lineWidth: 1
                        )
                }
        }
        .buttonStyle(.plain)
    }
}
