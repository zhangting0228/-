import Photos
import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var library: PhotoLibraryStore

    private var favoriteCount: Int {
        library.allAssets.filter(\.isFavorite).count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                progressCard
                statsGrid
                principlesCard
            }
            .padding(.horizontal, 18)
            .padding(.top, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("我的")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .foregroundStyle(Palette.oat)
            Text("你的整理记录只保存在这台设备上")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Palette.oat.opacity(0.58))
        }
    }

    private var progressCard: some View {
        OrganicCard {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Label("整理进度", systemImage: "circle.dotted.circle.fill")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.oat)
                    Spacer()
                    Text("\(Int(progress * 100))%")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.orange)
                }

                ProgressView(value: progress)
                    .tint(Palette.orange)
                    .scaleEffect(x: 1, y: 2.1)

                HStack(alignment: .lastTextBaseline, spacing: 5) {
                    Text("\(library.reviewedCount)")
                        .font(.system(size: 42, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.oat)
                    Text("/ \(library.allAssets.count) 项已作决定")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Palette.oat.opacity(0.58))
                }
            }
            .padding(20)
        }
    }

    private var statsGrid: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)],
            spacing: 12
        ) {
            statCard(
                title: "待删除",
                value: library.pendingAssets.count,
                unit: "项",
                icon: "trash.fill",
                color: Palette.terracotta
            )
            statCard(
                title: "系统收藏",
                value: favoriteCount,
                unit: "项",
                icon: "heart.fill",
                color: Palette.ochre
            )
            statCard(
                title: "照片与视频",
                value: library.allAssets.count,
                unit: "项",
                icon: "photo.stack.fill",
                color: Palette.clay
            )
            statCard(
                title: "视频",
                value: library.videoAssets.count,
                unit: "项",
                icon: "play.rectangle.fill",
                color: Palette.sage
            )
        }
    }

    private func statCard(
        title: String,
        value: Int,
        unit: String,
        icon: String,
        color: Color
    ) -> some View {
        OrganicCard {
            VStack(alignment: .leading, spacing: 15) {
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(color)
                    .frame(width: 43, height: 43)
                    .background(color.opacity(0.14), in: Circle())
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.oat.opacity(0.72))
                HStack(alignment: .lastTextBaseline, spacing: 4) {
                    Text("\(value)")
                        .font(.system(size: 33, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.oat)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Text(unit)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(Palette.orange)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(17)
        }
    }

    private var principlesCard: some View {
        OrganicCard {
            VStack(alignment: .leading, spacing: 16) {
                Text("从一开始就这样")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.oat)

                principle(icon: "infinity", title: "无限整理", text: "不限制每天整理的张数")
                principle(icon: "rectangle.slash.fill", title: "没有广告", text: "不会用广告打断你的相册")
                principle(icon: "iphone.gen3", title: "照片不离开设备", text: "不上传照片或视频")
            }
            .padding(20)
        }
    }

    private func principle(icon: String, title: String, text: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Palette.orange)
                .frame(width: 36, height: 36)
                .background(Palette.orange.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(Palette.oat)
                Text(text)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Palette.oat.opacity(0.56))
            }
        }
    }

    private var progress: Double {
        guard !library.allAssets.isEmpty else { return 0 }
        return min(1, Double(library.reviewedCount) / Double(library.allAssets.count))
    }
}
