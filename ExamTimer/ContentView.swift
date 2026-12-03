import SwiftUI
import Combine

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @State private var tab: Tab = .timer
    @State private var showSettings = false
    @State private var immersive = false
    @State private var manualLandscape = false

    enum Tab { case timer, history }

    var body: some View {
        GeometryReader { geo in
            Group {
                if immersive {
                    ImmersiveTimerView(onExit: exitImmersive)
                } else {
                    normalContent
                }
            }
            .onChange(of: geo.size) { _, size in
                handleGeometry(size)
            }
        }
        .onAppear {
            updateOrientationPolicy()
        }
        .onChange(of: store.mode) { _, _ in
            updateOrientationPolicy()
        }
        .onChange(of: tab) { _, _ in
            updateOrientationPolicy()
        }
        .onChange(of: store.immersiveAuto) { _, _ in
            updateOrientationPolicy()
        }
        .sheet(isPresented: $showSettings) {
            SettingsScreen().environmentObject(store)
        }
        .preferredColorScheme(store.theme.scheme)
        .tint(C.accent)
        .onReceive(Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()) { _ in
            store.tick()
        }
    }

    private var normalContent: some View {
        ZStack(alignment: .top) {
            C.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                header

                if store.mode == .review {
                    ReviewScreen()
                } else {
                    tabBar
                    Group {
                        if tab == .timer {
                            TimerScreen(onImmersive: requestImmersive)
                        } else {
                            HistoryScreen()
                        }
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = store.toast {
                Text(toast)
                    .font(.ui(13, .medium))
                    .foregroundStyle(C.accentInk)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(C.accent.opacity(0.94))
                    .clipShape(Capsule())
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toast)
    }

    private func requestImmersive() {
        guard store.isActive else {
            store.flash("先开始计时，再进入沉浸横屏")
            return
        }

        if OrientationSupport.isLandscape {
            withAnimation(.easeInOut(duration: 0.2)) { immersive = true }
            return
        }

        manualLandscape = true
        OrientationSupport.set(.allButUpsideDown, request: .landscape) { success in
            if !success {
                manualLandscape = false
                OrientationSupport.set(.portrait, request: .portrait)
                store.flash("请关闭竖屏方向锁定后再试")
            }
        }
    }

    private func exitImmersive() {
        withAnimation(.easeInOut(duration: 0.2)) { immersive = false }
        manualLandscape = false
        OrientationSupport.set(.portrait, request: .portrait)
    }

    private func handleGeometry(_ size: CGSize) {
        let landscape = size.width > size.height

        if landscape {
            if store.isActive, tab == .timer, !immersive,
               store.immersiveAuto || manualLandscape {
                withAnimation(.easeInOut(duration: 0.2)) { immersive = true }
                OrientationSupport.set(.allButUpsideDown)
            }
        } else if immersive {
            immersive = false
            manualLandscape = false
            OrientationSupport.set(.portrait)
        }
    }

    private func updateOrientationPolicy() {
        if !store.isActive || tab != .timer {
            if immersive {
                exitImmersive()
            } else {
                OrientationSupport.set(.portrait)
            }
            return
        }

        if immersive {
            OrientationSupport.set(.allButUpsideDown)
        } else if store.immersiveAuto || manualLandscape {
            OrientationSupport.set(.allButUpsideDown)
        } else {
            OrientationSupport.set(.portrait)
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(C.accent)
                .frame(width: 38, height: 38)
                .overlay(
                    Image(systemName: "timer")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(.white)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text("备考计时")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(C.text)
                Text(store.tagline.isEmpty ? "追风赶月莫停留，平芜尽处是春山" : store.tagline)
                    .font(.ui(11))
                    .foregroundStyle(C.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            Spacer()

            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(C.sub)
                    .frame(width: 38, height: 38)
                    .background(C.surface)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(C.lineSoft, lineWidth: 1))
            }
            .accessibilityLabel("设置")
        }
        .padding(.horizontal, 18)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            tabButton("计时", .timer)
            tabButton("记录", .history)
            Spacer()
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 8)
    }

    private func tabButton(_ title: String, _ value: Tab) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) { tab = value }
        } label: {
            Text(title)
                .font(.system(size: 13, weight: tab == value ? .semibold : .regular))
                .foregroundStyle(tab == value ? C.text : C.muted)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(tab == value ? C.surface : Color.clear)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(tab == value ? C.lineSoft : Color.clear, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}
