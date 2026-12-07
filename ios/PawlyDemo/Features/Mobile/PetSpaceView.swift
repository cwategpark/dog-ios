import SwiftUI
import SafariServices

struct PetSpaceView: View {
    @EnvironmentObject private var store: MobileAppStore
    @Environment(\.pawly) private var theme
    @Environment(\.scenePhase) private var scenePhase
    @State private var pets: [PetSummary] = []
    @State private var selectedPet: String?
    @State private var items: [AssetItem] = []
    @State private var cursor: String?
    @State private var busy = true
    @State private var error: String?
    @State private var paginationFailed = false
    @State private var petError: String?
    @State private var hasLoadedPets = false
    @State private var petLoadID = UUID()
    @State private var filter = "all"
    @State private var opened: AssetItem?
    @State private var studioIsPresented = false
    @State private var modelRefreshID = UUID()
    @State private var modelTitle = "宠物形象"
    @State private var assetLoadID = UUID()
    private var selectedPetSummary: PetSummary? {
        pets.first { $0.petId == selectedPet }
    }
    private var petName: String { selectedPetSummary?.resolvedName ?? "它" }
    private var visibleItems: [AssetItem] {
        items.filter { asset in
            let supported = asset.kind == "model" || asset.kind == "tryon" || (asset.kind == "photo" && asset.isUploadedPhoto)
            return supported && (filter == "all" || asset.kind == filter)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(selectedPet == nil ? "我的宠物与模型" : petName).font(.largeTitle.bold())
                        Text("Wagelpaw 宠物档案").font(.subheadline).foregroundStyle(theme.muted)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "pawprint").font(.title).foregroundStyle(theme.primary)
                        .padding(12).background(theme.primarySoft, in: Circle()).accessibilityHidden(true)
                }
                if let petError {
                    MobileEmpty(symbol: "arrow.clockwise", title: "宠物档案暂时无法同步", detail: petError) {
                        Task { await reloadPets() }
                    }
                }
                if !pets.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            Button {
                                guard selectedPet != nil else { return }
                                selectedPet = nil
                                modelRefreshID = UUID()
                                Task { await reloadAssets() }
                            } label: {
                                Text("全部宠物").font(.body.weight(.semibold))
                                    .padding(.horizontal, 18).frame(minHeight: 48)
                                    .foregroundStyle(theme.ink)
                                    .background(selectedPet == nil ? theme.accentSoft : theme.surface, in: Capsule())
                                    .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                            }.accessibilityAddTraits(selectedPet == nil ? .isSelected : [])
                                .accessibilityIdentifier("allPets")
                            ForEach(pets) { pet in
                                Button {
                                    guard selectedPet != pet.petId else { return }
                                    selectedPet = pet.petId
                                    modelRefreshID = UUID()
                                    Task { await reloadAssets() }
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "pawprint.fill")
                                        Text(pet.resolvedName ?? "未命名宠物")
                                    }.font(.body.weight(.semibold)).padding(.horizontal, 18).frame(minHeight: 48)
                                        .foregroundStyle(theme.ink)
                                        .background(selectedPet == pet.petId ? theme.accentSoft : theme.surface,
                                                    in: Capsule())
                                        .overlay(Capsule().stroke(theme.border, lineWidth: 1))
                                }.accessibilityAddTraits(selectedPet == pet.petId ? .isSelected : [])
                                    .accessibilityIdentifier("pet-\(pet.petId)")
                            }
                        }
                    }.accessibilityIdentifier("petSelector")
                    if let pet = selectedPetSummary {
                        Text("年龄：\(pet.ageDescription())")
                            .font(.callout).foregroundStyle(theme.muted)
                            .accessibilityIdentifier("petAge")
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Label(modelTitle, systemImage: "sparkle").font(.callout.weight(.semibold))
                        Spacer()
                        Text("静态模型").font(.caption).foregroundStyle(theme.muted)
                    }.padding(18)
                    PetModelStage(petID: selectedPet, refreshID: modelRefreshID, title: $modelTitle).frame(height: 310)
                    if modelTitle == "品种参考模型" {
                        Text("按你在网站确认的品种展示参考形象。")
                            .font(.footnote).foregroundStyle(theme.muted).padding(.horizontal, 18)
                    }
                    Button { studioIsPresented = true } label: {
                        HStack {
                            Label("创建宠物模型", systemImage: "cube")
                            Spacer()
                            Image(systemName: "chevron.right").accessibilityHidden(true)
                        }.font(.body.weight(.semibold)).padding(.horizontal, 18).frame(minHeight: 52)
                    }.accessibilityHint("打开 Wagelpaw 建模工作室，使用同一邮箱保存模型。")
                        .accessibilityIdentifier("websitePetStudio")
                }.background(theme.surfaceAlt, in: RoundedRectangle(cornerRadius: 24))
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    
                if pets.isEmpty && hasLoadedPets && petError == nil {
                    MobileCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("尚无宠物档案").font(.headline)
                            Text("用同一邮箱在官网保存宠物资料，返回这里即可同步。")
                                .foregroundStyle(theme.muted)
                        }
                    }
                }
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("宠物相册").font(.title2.bold())
                    }
                    Spacer()
                    if busy { ProgressView() }
                }
                Picker("作品类型", selection: $filter) {
                    Text("全部").tag("all")
                    Text("上传照片").tag("photo")
                    Text("预览图片").tag("tryon")
                    Text("模型").tag("model")
                }.pickerStyle(.segmented)
                    .onChange(of: filter) { _, _ in Task { await reloadAssets() } }
                if let error {
                    MobileEmpty(symbol: "photo.stack", title: "作品暂时无法同步", detail: error) {
                        Task {
                            if paginationFailed { await loadMore() }
                            else { await reloadAssets(clearItems: false) }
                        }
                    }
                }
                if visibleItems.isEmpty && !busy && error == nil && cursor == nil {
                    MobileEmpty(symbol: "photo.on.rectangle.angled", title: "暂无已保存的作品",
                                detail: "在官网工作室保存作品后，回到这里同步。")
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 14)], spacing: 14) {
                        ForEach(visibleItems) { asset in
                            Button { opened = asset } label: {
                                VStack(alignment: .leading, spacing: 10) {
                                    PrivateAssetThumbnail(asset: asset).frame(height: 160).clipped()
                                        .clipShape(RoundedRectangle(cornerRadius: 18))
                                    Text(assetTitle(asset)).font(.body.weight(.semibold)).foregroundStyle(theme.ink)
                                    if let date = asset.createdAt {
                                        Text(date, style: .date).font(.caption).foregroundStyle(theme.muted)
                                    }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain).contentShape(Rectangle()).accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
                                .accessibilityLabel(assetTitle(asset)).accessibilityIdentifier("asset-\(asset.kind == "model" ? "model" : "image")-\(asset.assetId)")
                        }
                    }
                }
                    if cursor != nil && error == nil {
                        Button("加载更多作品") { Task { await loadMore() } }
                            .buttonStyle(.bordered).frame(maxWidth: .infinity, minHeight: 48).disabled(busy)
                    }
            }.padding(20).frame(maxWidth: 850).frame(maxWidth: .infinity)
        }.background(theme.background).navigationTitle("宠物").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button { Task { await reload() } } label: { Label("同步", systemImage: "arrow.clockwise") }.disabled(busy)
            }
            .refreshable { await reload() }
            .task(id: store.websiteSyncRevision) { await reload() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active && !studioIsPresented { Task { await reload() } }
            }
            .sheet(item: $opened) { asset in NavigationStack { AssetDetailView(asset: asset) } }
            .sheet(isPresented: $studioIsPresented, onDismiss: {
                if store.me != nil { Task { await reload() } }
            }) {
                WebsiteBrowser(url: URL(string: "https://shop.wagelpaw.com/#pet-studio")!) { studioIsPresented = false }
                    .ignoresSafeArea()
            }
    }

    private func reload() async {
        if hasLoadedPets || petError != nil { modelRefreshID = UUID() }
        async let petUpdate: Void = reloadPets()
        async let albumUpdate: Void = reloadAssets(clearItems: false)
        _ = await (petUpdate, albumUpdate)
    }

    private func reloadPets() async {
        guard let homes = store.homes else { return }
        let operation = UUID()
        petLoadID = operation
        petError = nil
        do {
            let result = try await homes.pets()
            guard petLoadID == operation, !Task.isCancelled else { return }
            pets = result.pets
            hasLoadedPets = true
            if let selectedPet, !pets.contains(where: { $0.petId == selectedPet }) {
                self.selectedPet = nil
                await reloadAssets()
            }
        } catch {
            guard petLoadID == operation, !Task.isCancelled else { return }
            if !store.handleSessionError(error) { petError = store.friendly(error) }
        }
    }
    private func reloadAssets(clearItems: Bool = true) async {
        guard let assets = store.assets else { return }
        let operation = UUID()
        assetLoadID = operation
        let petID = selectedPet
        busy = true; error = nil; paginationFailed = false
        if clearItems { items = []; cursor = nil }
        defer { if assetLoadID == operation { busy = false } }
        do {
            let page = try await assets.list(kind: filter == "all" ? nil : filter, limit: 30, petId: petID)
            guard assetLoadID == operation, selectedPet == petID, !Task.isCancelled else { return }
            items = page.items; cursor = page.nextCursor
        } catch {
            guard assetLoadID == operation, !Task.isCancelled else { return }
            if !store.handleSessionError(error) { self.error = store.friendly(error) }
        }
    }
    private func loadMore() async {
        guard !busy, let cursor, let assets = store.assets else { return }
        let operation = assetLoadID
        let petID = selectedPet
        busy = true; error = nil
        defer { if assetLoadID == operation { busy = false } }
        do {
            let page = try await assets.list(kind: filter == "all" ? nil : filter, cursor: cursor, limit: 30, petId: petID)
            guard assetLoadID == operation, selectedPet == petID, !Task.isCancelled else { return }
            guard page.nextCursor != cursor else {
                throw MobileAPIError.invalidResponse("作品列表暂时无法继续加载，请重新同步。")
            }
            var existing = Set(items.map(\.assetId))
            items += page.items.filter { existing.insert($0.assetId).inserted }
            self.cursor = page.nextCursor
        } catch {
            guard assetLoadID == operation, !Task.isCancelled else { return }
            paginationFailed = true
            if !store.handleSessionError(error) { self.error = store.friendly(error) }
        }
    }
}

struct WebsiteBrowser: UIViewControllerRepresentable {
    let url: URL
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { onFinish() }
    }
}

private extension AssetItem {
    var isUploadedPhoto: Bool {
        kind == "photo" && (kindRole == "upload" || (kindRole == nil && source == nil && sourceJobId == nil))
    }
}

func assetTitle(_ asset: AssetItem) -> String {
    switch asset.kind {
    case "tryon": return "商品预览"
    case "outfit": return "试穿作品"
    case "model":
        if asset.isReferenceModel == true || asset.source == "confirmed-breed-reference" { return "品种参考模型" }
        return ["photo-generated", "text-generated"].contains(asset.source ?? "") ? "专属宠物模型" : "宠物模型"
    case "cartoon": return "宠物画像"
    case "photo": return "上传照片"
    default: return "网站作品"
    }
}

struct PrivateAssetThumbnail: View {
    let asset: AssetItem
    @EnvironmentObject private var store: MobileAppStore
    @Environment(\.pawly) private var theme
    @State private var image: UIImage?
    @State private var failed = false
    var body: some View {
        GeometryReader { geometry in
            ZStack {
            theme.surfaceAlt
            if asset.kind == "model" {
                VStack(spacing: 12) {
                    Image(systemName: "cube.transparent").font(.system(size: 38))
                    Text("3D 模型").font(.callout)
                }.foregroundStyle(theme.ink)
            } else if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height).clipped().accessibilityHidden(true)
            } else if failed {
                Label("打开作品", systemImage: "photo").foregroundStyle(theme.muted)
            } else { ProgressView() }
            }.frame(width: geometry.size.width, height: geometry.size.height).clipped()
        }.accessibilityLabel(assetTitle(asset))
            .task(id: "\(store.sessionID)-\(asset.assetId)") {
                guard asset.kind != "model" else { return }
                image = nil
                failed = false
                do {
                    guard let data = try await store.assets?.data(for: asset), !Task.isCancelled else { return }
                    image = UIImage(data: data); failed = image == nil
                } catch {
                    if !Task.isCancelled { failed = true; store.handleSessionError(error) }
                }
            }
    }
}

struct AssetDetailView: View {
    let asset: AssetItem
    @EnvironmentObject private var store: MobileAppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pawly) private var theme
    @State private var data: Data?
    @State private var error: String?
    @State private var attempt = 0
    var body: some View {
        VStack(spacing: 20) {
            if let data {
                if asset.kind == "model", asset.format?.lowercased() == "glb" {
                    GLBModelView(data: data, readinessIdentifier: "archiveModelReady").frame(maxHeight: .infinity)
                } else if let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit().padding(12).accessibilityIdentifier("privateAssetImage")
                } else {
                    MobileEmpty(symbol: "doc", title: "暂不支持预览此格式", detail: "作品仍保存在你的账号中。")
                }
            } else if let error {
                MobileEmpty(symbol: "exclamationmark.circle", title: "作品暂时打不开", detail: error) { attempt += 1 }
            } else { ProgressView("正在读取作品").frame(maxHeight: .infinity) }
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(theme.background)
            .navigationTitle(assetTitle(asset)).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("完成") { dismiss() } }
            .task(id: attempt) {
                error = nil
                do {
                    if asset.kind == "model" {
                        guard asset.format?.lowercased() == "glb" else {
                            error = "暂不支持预览此模型格式。"; return
                        }
                        data = try await store.modelBytes(asset: asset)
                    } else { data = try await store.assets?.data(for: asset) }
                } catch {
                    if !store.handleSessionError(error) { self.error = store.friendly(error) }
                }
            }
    }
}
