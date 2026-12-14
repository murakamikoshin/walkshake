import SwiftUI
import UIKit

// デザイン案（docs/ui/style.css）の値をそのまま持つ。独自の色や大きさは足さない

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

enum Theme {
    static let bg = Color.black
    static let text = Color(hex: 0xFAFAFA)
    static let well = Color(hex: 0x18181A)         // --well 補助面
    static let quiet = Color(hex: 0xABADB1)        // --quiet 補足文
    static let line = Color(hex: 0x292A2B)         // --line
    static let postLine = Color(hex: 0x242426)     // .post の上の線
    static let tabLine = Color(hex: 0x252527)      // .tabs の上の線
    static let acc = Color(hex: 0x2BE36F)          // ロゴの点・友達の枠
    static let red = Color(hex: 0xFF5768)          // いいね・注意操作
    static let minor = Color(hex: 0x242426)        // .minor ボタン
    static let outline = Color(hex: 0x505052)      // .outline の枠
    static let bare = Color(hex: 0xBCBEC1)         // .bare の文字
    static let field = Color(hex: 0x1B1B1E)        // 入力欄
    static let label = Color(hex: 0xBCBCC0)        // 入力欄の見出し
    static let sheet = Color(hex: 0x19191C)        // シート
    static let sheetWell = Color(hex: 0x303033)    // シートの中の入力欄・ボタン
    static let grabber = Color(hex: 0x545458)
    static let ringRead = Color(hex: 0x39393C)
    static let notice = Color(hex: 0x222225)
    static let time = Color(hex: 0xCECED1)
    static let toggleOff = Color(hex: 0x464649)
    static let toggleOn = Color(hex: 0x23BD5C)
    static let segment = Color(hex: 0x38383C)
    static let slimTrack = Color(hex: 0x323234)
    static let pollBar = Color(hex: 0xA3ECBF)
    static let pollOption = Color(hex: 0xF1F1F2)
    static let placeOn = Color(hex: 0xE2F4E8)
    static let placeOff = Color(hex: 0x19191B)
    static let divider = Color.white.opacity(0.07)  // .item + .item

    // 前の版の名前（中身はデザイン案の色）
    static let ink = text
    static let mute = quiet
    static let s1 = well
    static let s2 = minor
    static let heart = red
}

/// ロゴ（支給のSVG。縦横比 486:84）
struct Logo: View {
    var width: CGFloat = 135
    var body: some View {
        Image("WalkshakeWordmark")
            .renderingMode(.original)
            .resizable()
            .scaledToFit()
            .frame(width: width, height: width * 84 / 486)
            .accessibilityLabel("Walkshake")
    }
}

/// デザイン案の線のアイコン（ui.js の paths をアセットにしたもの。線の太さ 1.75/24）
struct Icon: View {
    let name: String
    var size: CGFloat = 23
    var body: some View {
        Image("i." + name).renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// 写真を設定していない人のアイコン：#424853 に名前の1文字目
struct LetterIcon: View {
    let name: String
    var size: CGFloat = 38
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(Color(hex: 0x424853))
            .frame(width: size, height: size)
            .overlay(Text(String(name.prefix(1))).font(.system(size: size * 0.4, weight: .semibold)).foregroundColor(Theme.text))
    }
}

// MARK: - ボタン（.btn / .minor / .outline / .bare）

enum BtnKind { case primary, minor, outline, bare, minorRed, sheetMinor, sheetMinorRed }

struct Btn<Label: View>: View {
    var kind: BtnKind = .primary
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { label() }
                .font(.callout.weight(.semibold))
                .frame(maxWidth: .infinity).frame(minHeight: 49)
                .padding(.horizontal, 14)
                .foregroundColor(fg)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(bgColor))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(kind == .outline ? Theme.outline : .clear, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }

    private var bgColor: Color {
        switch kind {
        case .primary: return Theme.text
        case .minor, .minorRed: return Theme.minor
        case .sheetMinor, .sheetMinorRed: return Theme.sheetWell
        case .outline, .bare: return .clear
        }
    }
    private var fg: Color {
        switch kind {
        case .primary: return Color(hex: 0x0A0A0A)
        case .bare: return Theme.bare
        case .minorRed, .sheetMinorRed: return Theme.red
        default: return Theme.text
        }
    }
}

extension Btn where Label == Text {
    init(_ title: String, kind: BtnKind = .primary, action: @escaping () -> Void) {
        self.kind = kind; self.action = action; self.label = { Text(title) }
    }
}

/// 押した状態と無効状態を区別。動きを減らす設定では明度だけを変える。
struct PressStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(!enabled ? 0.46 : (configuration.isPressed ? 0.72 : 1))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: configuration.isPressed ? 0.09 : 0.16), value: configuration.isPressed)
    }
}

/// 44pt の当たり判定を持つアイコンボタン
struct IconButton: View {
    let name: String
    var size: CGFloat = 23
    var label: String
    var tint: Color = Theme.text
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Icon(name: name, size: size).foregroundColor(tint).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

// 古い呼び名のまま使っている所のため
struct PrimaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View { Btn(title, kind: .primary, action: action) }
}
struct SecondaryButton: View {
    let title: String
    let action: () -> Void
    var body: some View { Btn(title, kind: .minor, action: action) }
}

// MARK: - 文字

extension Font {
    static let h2 = Font.title.bold()
    static let h3 = Font.headline.bold()
}

struct H2: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.h2).kerning(-0.8).lineSpacing(5).accessibilityAddTraits(.isHeader).foregroundColor(Theme.text).fixedSize(horizontal: false, vertical: true)
    }
}

/// .hint：14px・行間1.7・#ABADB1
struct Hint: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.subheadline).lineSpacing(14 * 0.7 - 3).foregroundColor(Theme.quiet).fixedSize(horizontal: false, vertical: true)
    }
}

/// .small：13px・#ABADB1
struct Small: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.footnote).foregroundColor(Theme.quiet)
    }
}

// MARK: - 画面の枠

/// .navline：戻る・真ん中の見出し（16px）・右の操作
struct NavLine<Trailing: View>: View {
    let title: String
    var onBack: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                IconButton(name: "back", label: "戻る") { if let b = onBack { b() } else { dismiss() } }
                Spacer()
                trailing()
            }
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.78)
                .frame(maxWidth: 240).padding(.horizontal, 55).allowsHitTesting(false).accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, 9).frame(height: 52)
        .foregroundColor(Theme.text)
    }
}

extension NavLine where Trailing == EmptyView {
    init(_ title: String, onBack: (() -> Void)? = nil) {
        self.title = title; self.onBack = onBack; self.trailing = { EmptyView() }
    }
}

/// .page：見出しつきの1画面（中身はスクロール、下に固定のボタンを置ける）
struct PageScreen<Content: View, Bottom: View>: View {
    let title: String
    var onBack: (() -> Void)?
    var scroll = true
    var tabRoot = false
    @ViewBuilder let content: () -> Content
    @ViewBuilder var bottom: () -> Bottom

    var body: some View {
        VStack(spacing: 0) {
            if tabRoot {
                Text(title).font(.h3)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .accessibilityAddTraits(.isHeader)
            } else {
                NavLine(title, onBack: onBack)
            }
            if scroll {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) { content() }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 21).padding(.top, 20).padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)
            } else {
                VStack(alignment: .leading, spacing: 14) { content() }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.horizontal, 21).padding(.top, 20)
            }
            VStack(spacing: 0) { bottom() }.padding(.horizontal, 21).padding(.bottom, 16)
        }
        .background(Theme.bg.ignoresSafeArea())
        .foregroundColor(Theme.text)
        .toolbar(.hidden, for: .navigationBar)
        .swipeBack(enabled: !tabRoot, onBack: onBack)
    }
}

extension PageScreen where Bottom == EmptyView {
    init(title: String, onBack: (() -> Void)? = nil, scroll: Bool = true, tabRoot: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.onBack = onBack; self.scroll = scroll; self.tabRoot = tabRoot; self.content = content; self.bottom = { EmptyView() }
    }
}

// MARK: - かたまり（.block）と行（.item / .setting）

struct Block<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        _VariadicView.Tree(DividedLayout()) { content() }
            .background(Theme.well)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// 行と行の間に細い線（.item + .item）
struct DividedLayout: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        VStack(spacing: 0) {
            ForEach(children) { c in
                c
                if c.id != children.last?.id { Rectangle().fill(Theme.divider).frame(height: 1) }
            }
        }
    }
}

/// 見出し（.block の前の b）
struct BlockTitle: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).font(.callout.bold()).foregroundColor(Theme.text).padding(.top, 8) }
}

/// .item：アイコン・文字・補足・右向き矢印
struct ItemRow: View {
    var icon: String?
    let title: String
    var sub: String?
    var chevron = true
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let i = icon { Icon(name: i, size: 21) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    if let s = sub { Text(s).font(.footnote).foregroundColor(Theme.quiet) }
                }
                Spacer(minLength: 0)
                if chevron { Icon(name: "right", size: 16) }
            }
            .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 55).contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .foregroundColor(Theme.text)
    }
}

/// 人の行（アイコン42・名前・補足・右の操作）
struct PersonRow<Trailing: View>: View {
    let uid: String
    let name: String
    var iconv = 0
    let sub: String
    @ViewBuilder var trailing: () -> Trailing
    var body: some View {
        HStack(spacing: 10) {
            Avatar(uid: uid, name: name, iconv: iconv, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.bold()).lineLimit(1)
                Text(sub).font(.footnote).foregroundColor(Theme.quiet).lineLimit(2)
            }
            Spacer(minLength: 0)
            trailing()
        }
        .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 55)
        .foregroundColor(Theme.text)
    }
}

/// .setting のスイッチ（47×28）
struct SettingSwitch: View {
    let title: String
    @Binding var on: Bool
    var body: some View {
        Button { withAnimation(.easeOut(duration: 0.18)) { on.toggle() } } label: {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule().fill(on ? Theme.toggleOn : Theme.toggleOff).frame(width: 47, height: 28)
                    Circle().fill(Color.white).frame(width: 22, height: 22).padding(3)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 55).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(Theme.text)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(on ? "オン" : "オフ")
        .accessibilityAddTraits(.isButton)
    }
}

/// 入力欄（.page input）。見出しは13px #BCBCC0
struct LabeledField: View {
    let label: String
    @Binding var text: String
    var placeholder = ""
    var keyboard: UIKeyboardType = .default
    var ascii = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.footnote.weight(.medium)).foregroundColor(Theme.label)
            FieldBox(text: $text, placeholder: placeholder, keyboard: keyboard, ascii: ascii).accessibilityLabel(label)
        }
    }
}

struct FieldBox: View {
    @Binding var text: String
    var placeholder = ""
    var keyboard: UIKeyboardType = .default
    var ascii = false
    var center = false
    var fill: Color = Theme.field
    @FocusState private var focused: Bool
    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).foregroundColor(Theme.quiet))
            .focused($focused).tint(Theme.acc)
            .font(.body).multilineTextAlignment(center ? .center : .leading)
            .keyboardType(keyboard)
            .textInputAutocapitalization(ascii ? .never : .sentences).autocorrectionDisabled(ascii)
            .padding(.horizontal, 15).frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(focused ? Theme.acc : .clear, lineWidth: 1.5).allowsHitTesting(false))
            .foregroundColor(.white)
    }
}

/// 選ぶ欄（select と同じ見た目）
struct SelectBox<T: Hashable>: View {
    let label: String
    @Binding var value: T
    let options: [T]
    let title: (T) -> String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.footnote.weight(.medium)).foregroundColor(Theme.label)
            Menu {
                Picker(label, selection: $value) { ForEach(options, id: \.self) { Text(title($0)).tag($0) } }
            } label: {
                HStack {
                    Text(title(value)).font(.body).foregroundColor(.white)
                    Spacer()
                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundColor(.white)
                }
                .padding(.horizontal, 15).frame(minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.field))
            }
        }
    }
}

/// .art：角丸26の絵の枠。真ん中に56のアイコン。
/// 許可などの案内には枠と記号だけを表示する。
struct Art<Inner: View>: View {
    var icon: String
    var height: CGFloat = 250
    @ViewBuilder var inner: () -> Inner
    var body: some View {
        ZStack {
            Color(hex: 0x121315)
            inner()
            LinearGradient(colors: [Color.black.opacity(0.33), Color.black.opacity(0.53)], startPoint: .top, endPoint: .bottom)
            Icon(name: icon, size: 56).foregroundColor(.white)
        }
        .frame(maxWidth: .infinity).frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

extension Art where Inner == EmptyView {
    init(icon: String, height: CGFloat = 250) { self.icon = icon; self.height = height; self.inner = { EmptyView() } }
}

// MARK: - シート（.sheet）

/// 下から出るシート：角丸25・#19191C・つまみ・見出しと閉じる
struct SheetBox<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title).font(.h3)
                Spacer()
                IconButton(name: "close", label: "閉じる") { dismiss() }
            }
            .padding(.bottom, 8)
            content()
        }
        .padding(.horizontal, 21).padding(.top, 10).padding(.bottom, 20)
        .foregroundColor(Theme.text)
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.sheet)
        .presentationCornerRadius(25)
    }
}

/// 中身の高さに合わせたシート
struct FitSheet: ViewModifier {
    @State private var h: CGFloat = 300
    func body(content: Content) -> some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .background(GeometryReader { g in Color.clear.onAppear { h = g.size.height }.onChange(of: g.size.height) { _, v in h = v } })
            .presentationDetents([.height(h + 20)])
    }
}

extension View {
    func fitSheet() -> some View { modifier(FitSheet()) }
}

// MARK: - 短い知らせ（#flash）

@MainActor
final class Toaster: ObservableObject {
    static let shared = Toaster()
    @Published var text: String?
    private var task: Task<Void, Never>?
    func show(_ t: String) {
        task?.cancel()
        UIAccessibility.post(notification: .announcement, argument: t)
        withAnimation(.easeOut(duration: 0.2)) { text = t }
        task = Task { try? await Task.sleep(nanoseconds: 2_300_000_000); if !Task.isCancelled { withAnimation { text = nil } } }
    }
}

struct ToastLayer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var t = Toaster.shared
    var body: some View {
        VStack {
            Spacer()
            if let s = t.text {
                Text(s).font(.subheadline.weight(.semibold)).foregroundColor(Color(hex: 0x121212))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 21).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(hex: 0xF9FAF9)))
                    .shadow(color: .black.opacity(0.4), radius: 10, y: 3)
                    .padding(.bottom, 90)
                    .padding(.horizontal, 16)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 8)))
            }
        }
        .allowsHitTesting(false)
    }
}

@MainActor func toast(_ s: String) { Toaster.shared.show(s) }

extension Date {
    /// 「12分前」「3時間前」
    var ago: String {
        let s = Int(Date().timeIntervalSince(self))
        if s < 60 { return "たった今" }
        if s < 3600 { return "\(s / 60)分前" }
        if s < 86400 { return "\(s / 3600)時間前" }
        return "\(s / 86400)日前"
    }
}
