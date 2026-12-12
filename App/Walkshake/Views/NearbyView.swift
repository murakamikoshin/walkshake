import SwiftUI
import UIKit

struct FoundPerson: Identifiable { let id: String; let name: String }

/// 近くの人と：開いている間、同じ画面を開いている近くの人と、見つかったそばから即すれ違う。選ばない・待たない
struct NearbyView: View {
    @EnvironmentObject var app: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var found: [FoundPerson] = []
    @State private var pulse = false

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                Text("近くの人とすれ違う").font(.system(size: 17, weight: .heavy)).frame(height: 56)
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().stroke(Theme.ink.opacity(0.6), lineWidth: 1.5).frame(width: 90, height: 90)
                            .scaleEffect(pulse ? 2.8 : 0.8).opacity(pulse ? 0 : 0.6)
                            .animation(.easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(i) * 0.8), value: pulse)
                    }
                    LetterIcon(name: app.name.isEmpty ? "?" : app.name, size: 76)
                }
                .frame(height: 250).clipped()
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(found) { f in
                            HStack(spacing: 12) {
                                LetterIcon(name: f.name, size: 44)
                                Text(f.name).font(.system(size: 15, weight: .bold))
                                Spacer()
                            }
                            .padding(.horizontal, 16).padding(.vertical, 8)
                            .transition(.scale.combined(with: .opacity))
                        }
                    }
                }
                SecondaryButton(title: "やめる") { dismiss() }.padding(16)
            }
        }
        .foregroundColor(Theme.ink)
        .onAppear {
            pulse = true
            UIApplication.shared.isIdleTimerDisabled = true
            app.nearby.onFound = { uid, name, secs in
                guard !found.contains(where: { $0.id == uid }) else { return }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { found.append(FoundPerson(id: uid, name: name)) }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                app.metNearby(uid: uid, name: name, seconds: secs)
            }
            app.nearby.start(uid: app.uid, name: app.name)
        }
        .onDisappear {
            app.nearby.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}
