import SwiftUI

struct ImmersiveTimerView: View {
    @EnvironmentObject private var store: Store
    let onExit: () -> Void

    private let bg = Color(red: 0.035, green: 0.055, blue: 0.045)
    private let card = Color.white.opacity(0.055)
    private let line = Color.white.opacity(0.10)
    private let danger = Color(red: 0.92, green: 0.35, blue: 0.32)

    var body: some View {
        GeometryReader { geo in
            let small = geo.size.width < 760
            let side = max(22, max(geo.safeAreaInsets.leading, geo.safeAreaInsets.trailing) + 14)

            ZStack {
                background

                HStack(spacing: small ? 22 : 34) {
                    clockPanel(small: small)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    controls(small: small)
                        .frame(width: small ? 250 : 286)
                }
                .padding(.leading, side)
                .padding(.trailing, side)
                .padding(.top, max(58, geo.safeAreaInsets.top + 44))
                .padding(.bottom, max(20, geo.safeAreaInsets.bottom + 10))

                VStack(spacing: 0) {
                    topBar(small: small)
                    Spacer()
                }
                .padding(.horizontal, side)
                .padding(.top, max(14, geo.safeAreaInsets.top + 4))
            }
            .ignoresSafeArea()
        }
        .statusBar(hidden: true)
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }

    private var background: some View {
        ZStack {
            bg
            RadialGradient(colors: [C.accent.opacity(0.16), .clear],
                           center: .topLeading,
                           startRadius: 0,
                           endRadius: 620)
            RadialGradient(colors: [Color.blue.opacity(0.08), .clear],
                           center: .bottomTrailing,
                           startRadius: 0,
                           endRadius: 520)
        }
    }

    private func topBar(small: Bool) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(C.accent)
                .frame(width: 26, height: 26)
                .overlay(
                    Image(systemName: "timer")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white)
                )

            Text("备考计时")
                .font(.system(size: small ? 13 : 14, weight: .semibold))
                .foregroundStyle(.white)

            Text("沉浸模式")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.white.opacity(0.55))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.07))
                .clipShape(Capsule())

            Spacer()

            Button(action: onExit) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 11, weight: .semibold))
                    Text("退出")
                        .font(.system(size: 11, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.72))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.white.opacity(0.07))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.08), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("退出沉浸模式")
        }
    }

    private func clockPanel(small: Bool) -> some View {
        VStack(alignment: .leading, spacing: small ? 8 : 11) {
            HStack(spacing: 8) {
                Circle()
                    .fill(store.mode == .paused ? Color.orange : C.accent)
                    .frame(width: 7, height: 7)

                Text(store.mode == .paused ? "已暂停" : "进行中")
                    .font(.system(size: small ? 11 : 12, weight: .semibold))
                    .foregroundStyle(store.mode == .paused ? Color.orange : C.accent)

                if store.limitMs > 0 {
                    Text("剩余 \(Fmt.clock(max(0, store.limitMs - store.elapsedMs)))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.52))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.06))
                        .clipShape(Capsule())
                }
            }

            Text(Fmt.clock(store.elapsedMs))
                .font(.system(size: small ? 58 : 78, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.62)

            Text("总时长")
                .font(.system(size: small ? 10 : 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.42))

            HStack(spacing: 8) {
                Text("第 \(store.segments.count + 1) 题")
                    .font(.system(size: small ? 12 : 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.86))

                Text("本段 \(Fmt.seg(store.currentSegMs))")
                    .font(.system(size: small ? 12 : 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.52))

                Text("· \(store.segments.count) 段")
                    .font(.system(size: small ? 11 : 12))
                    .foregroundStyle(.white.opacity(0.40))
            }

            if store.limitMs > 0 {
                VStack(alignment: .leading, spacing: 5) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.09))
                            Capsule()
                                .fill(C.accent)
                                .frame(width: max(4, g.size.width * store.progress))
                        }
                    }
                    .frame(height: 4)

                    Text("已用 \(Int(store.progress * 100))%")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.white.opacity(0.40))
                }
                .frame(maxWidth: 260)
            }
        }
    }

    private func controls(small: Bool) -> some View {
        VStack(spacing: 10) {
            Button {
                if store.mode == .paused {
                    store.resume()
                } else {
                    store.mark()
                }
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: store.mode == .paused ? "play.fill" : "plus.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.mode == .paused ? "继续计时" : "记一段")
                            .font(.system(size: 16, weight: .semibold))
                        Text(store.mode == .paused ? "接着上一段" : "第 \(store.segments.count + 1) 题")
                            .font(.system(size: 9, weight: .medium))
                            .opacity(0.72)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Color(red: 0.02, green: 0.14, blue: 0.10))
                .padding(.horizontal, 18)
                .frame(height: small ? 62 : 70)
                .background(
                    LinearGradient(colors: [C.accent, C.accent.opacity(0.78)],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing)
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: C.accent.opacity(0.18), radius: 16, y: 8)
            }
            .buttonStyle(.plain)

            HStack(spacing: 9) {
                if store.mode == .running {
                    smallButton("pause.fill", "暂停") {
                        store.pause()
                    }
                }

                smallButton("arrow.uturn.backward", "撤销") {
                    store.undo()
                }

                smallButton("rectangle.portrait.and.arrow.right", "竖屏") {
                    onExit()
                }
            }

            LongPressEndButton(action: {
                store.end()
            }, danger: danger, small: small)

            Text("长按结束按钮 1.5 秒，防止误触")
                .font(.system(size: 9))
                .foregroundStyle(.white.opacity(0.32))
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func smallButton(_ icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundStyle(.white.opacity(0.72))
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(card)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(line, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct LongPressEndButton: View {
    let action: () -> Void
    let danger: Color
    let small: Bool
    @State private var pressing = false

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(danger.opacity(pressing ? 0.20 : 0.11))

            GeometryReader { g in
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(danger.opacity(0.25))
                    .frame(width: pressing ? g.size.width : 0)
                    .animation(.linear(duration: 1.5), value: pressing)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            HStack(spacing: 7) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 13, weight: .semibold))
                Text(pressing ? "继续按住…" : "长按结束")
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(danger)
            .frame(maxWidth: .infinity)
            .frame(height: small ? 48 : 52)
        }
        .frame(height: small ? 48 : 52)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(danger.opacity(0.22), lineWidth: 1)
        )
        .scaleEffect(pressing ? 0.985 : 1)
        .animation(.easeOut(duration: 0.14), value: pressing)
        .onLongPressGesture(minimumDuration: 1.5, maximumDistance: 40, pressing: { value in
            pressing = value
        }, perform: {
            pressing = false
            action()
        })
        .accessibilityLabel("长按结束计时")
    }
}
