import SwiftUI

/// 「完了」したときだけ確認画面の写真と編集値をまとめて置き換える。
struct PhotoEditor: View {
    let original: UIImage
    let onCancel: () -> Void
    let onApply: (PhotoEdit, UIImage) -> Void
    @State private var group: String
    @State private var draft: PhotoEdit
    @State private var rendered: PhotoEdit
    @State private var preview: UIImage
    @State private var tile: UIImage?
    @State private var failed = false
    @GestureState private var comparing = false
    @State private var compareToggle = false

    init(original: UIImage, initial: PhotoEdit, initialPreview: UIImage,
         onCancel: @escaping () -> Void, onApply: @escaping (PhotoEdit, UIImage) -> Void) {
        self.original = original
        self.onCancel = onCancel
        self.onApply = onApply
        _group = State(initialValue: initial.look?.group ?? PhotoLook.groups[0])
        _draft = State(initialValue: initial)
        _rendered = State(initialValue: initial)
        _preview = State(initialValue: initialPreview)
    }

    var body: some View {
        VStack(spacing: 6) {
            VStack(spacing: 4) {
                HStack {
                    IconButton(name: "close", label: "加工をキャンセル", action: onCancel)
                    Spacer()
                    Text(draft.look?.name ?? "フィルター").font(.headline)
                    Spacer()
                    Button("完了") {
                        onApply(draft.isOriginal ? PhotoEdit() : draft, preview)
                    }
                    .frame(minWidth: 44, minHeight: 44).font(.headline).foregroundStyle(Theme.acc)
                    .buttonStyle(PressStyle())
                    .disabled(draft != rendered || failed || comparing || compareToggle)
                }
                .padding(.horizontal, 14)
                photo
            }
            .swipeBack(onBack: onCancel)
            if failed {
                Text("加工できませんでした。別のフィルターをお試しください。")
                    .foregroundStyle(Theme.red).font(.footnote)
            }
            HStack(spacing: 12) {
                Text("強さ").font(.subheadline)
                Slider(value: $draft.intensity, in: 0...1, step: 0.01)
                    .tint(Theme.acc).accessibilityLabel("フィルターの強さ")
                Text(draft.look == nil ? "—" : "\(draft.percent)%")
                    .font(.subheadline.monospacedDigit()).frame(minWidth: 46, alignment: .trailing)
            }
            .frame(minHeight: 44).padding(.horizontal, 20)
            .foregroundStyle(draft.look == nil ? Theme.quiet : Theme.text)
            .disabled(draft.look == nil)
            categories
            thumbnails
        }
        .padding(.bottom, 10)
        .onAppear { if tile == nil { tile = original.squared(144) } }
        .onChange(of: draft) { _, _ in compareToggle = false }
        .task(id: draft) { await updatePreview(draft) }
    }

    private var photo: some View {
        let showSource = comparing || compareToggle
        return Image(uiImage: showSource ? original : preview)
            .resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Text(showSource ? "オリジナル" : "長押しで原画と比較")
                    .font(.caption.weight(.medium)).padding(.vertical, 7).padding(.horizontal, 12)
                    .background(.black.opacity(0.68), in: Capsule()).padding(.bottom, 10)
                    .allowsHitTesting(false)
            }
            .overlay { if draft != rendered && !failed && !showSource { ProgressView().tint(.white) } }
            .gesture(LongPressGesture(minimumDuration: 0.15).sequenced(before: DragGesture(minimumDistance: 0))
                .updating($comparing) { value, held, _ in
                    if case .second(true, _) = value { held = true }
                })
            .accessibilityLabel(showSource ? "原画を表示中。加工後に戻す" : "プレビュー。原画と比較する")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { compareToggle.toggle() }
    }

    private var categories: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(PhotoLook.groups, id: \.self) { name in
                        Button { group = name } label: {
                            Text(name).font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 13).padding(.vertical, 7)
                                .foregroundStyle(name == group ? .black : Theme.quiet)
                                .background(name == group ? Theme.text : .clear, in: Capsule())
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle()).id(name)
                        .accessibilityAddTraits(name == group ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 14)
            }
            .onChange(of: group, initial: true) { _, value in proxy.scrollTo(value, anchor: .center) }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var thumbnails: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    option(nil)
                    ForEach(PhotoLook.catalog.filter { $0.group == group }) { look in option(look) }
                }
                .padding(.horizontal, 16).padding(.vertical, 3)
            }
            .onChange(of: group, initial: true) { _, value in
                if let selected = draft.look, selected.group == value {
                    proxy.scrollTo(selected.id, anchor: .center)
                } else {
                    proxy.scrollTo("なし", anchor: .leading)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func option(_ look: PhotoLook?) -> some View {
        let title = look?.name ?? "なし"
        let active = draft.look == look
        return Button {
            draft = PhotoEdit(look: look, intensity: draft.isOriginal || look == nil ? 1 : draft.intensity)
        } label: {
            VStack(spacing: 6) {
                LookThumbnail(source: tile, look: look)
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(active ? Theme.acc : .clear, lineWidth: 2))
                Text(title).font(.caption.weight(.medium)).foregroundStyle(active ? Theme.acc : Theme.text)
            }
        }
        .id(title).buttonStyle(PressStyle())
        .accessibilityLabel(title).accessibilityAddTraits(active ? .isSelected : [])
    }

    @MainActor private func updatePreview(_ request: PhotoEdit) async {
        failed = false
        guard request != rendered else { return }
        if request.isOriginal { preview = original; rendered = request; return }
        // ドラッグ中は古い要求を破棄し、別の設定の画像を確定しない。
        do { try await Task.sleep(for: .milliseconds(40)) } catch { return }
        let result = await LookRenderer.shared.render(original, edit: request)
        guard !Task.isCancelled, draft == request else { return }
        guard let result else { failed = true; return }
        preview = result
        rendered = request
    }
}

private struct LookThumbnail: View {
    let source: UIImage?
    let look: PhotoLook?
    @State private var image: UIImage?

    var body: some View {
        Theme.well.frame(width: 60, height: 60)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() }
                else { ProgressView().controlSize(.small) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .task(id: source != nil) {
                guard let source else { return }
                let result = await LookRenderer.shared.render(source, edit: PhotoEdit(look: look))
                if !Task.isCancelled { image = result ?? source }
            }
    }
}
