import SwiftUI
import Combine

struct ContentView: View {
    @State private var step = 1
    @State private var worry = ""
    @State private var seconds = 60
    @State private var quote = ""

    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    let quotes = [
        "煩惱已經隨著雪球融化了，深呼吸，一切都會好起來的。",
        "你已經做得很好了，接下來就放心交給時間吧。",
        "烏雲終究會散去，溫暖的陽光一直都在等著你。",
        "把心清空一點，才裝得下接下來的好運氣喔。"
    ]

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [.indigo, .black],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 30) {
                Text("煩惱融化所")
                    .font(.largeTitle)
                    .bold()
                    .foregroundStyle(.white)
                    .padding(.top, 40)

                Spacer()

                if step == 1 {
                    Circle()
                        .fill(Color.cyan.opacity(0.8))
                        .frame(width: 200, height: 200)
                        .shadow(color: .cyan, radius: 20)

                    TextField("寫下讓你煩心的事...", text: $worry)
                        .padding()
                        .background(Color.white)
                        .foregroundStyle(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .environment(\.colorScheme, .light)
                        .padding(.horizontal, 30)

                    Spacer()

                    Button("封存進雪球") {
                        seconds = 60
                        step = 2
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.cyan)
                    .disabled(worry.isEmpty)
                    .padding(.bottom, 40)
                } else if step == 2 {
                    let progress = Double(60 - seconds) / 60.0

                    ZStack {
                        Circle()
                            .fill(Color.cyan.opacity(0.8))

                        Circle()
                            .fill(Color.orange.opacity(progress))

                        Text(worry)
                            .font(.headline)
                            .bold()
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                            .padding(20)
                            .opacity(1.0 - progress)
                    }
                    .frame(width: 200, height: 200)
                    .shadow(color: seconds >= 30 ? .cyan : .orange, radius: 20)
                    .scaleEffect(1.0 - 0.8 * progress)
                    .animation(.linear(duration: 1), value: seconds)

                    Text("雪球融化中... 剩餘 \(seconds) 秒")
                        .foregroundStyle(.white)

                    Spacer()
                } else if step == 3 {
                    Image(systemName: "sparkles")
                        .font(.system(size: 70))
                        .foregroundStyle(.yellow)

                    Text(quote)
                        .font(.title3)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)

                    Spacer()

                    Button("再放下一件煩惱") {
                        worry = ""
                        step = 1
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .padding(.bottom, 40)
                }
            }
        }
        .onReceive(timer) { _ in
            if step == 2 {
                if seconds > 0 {
                    seconds -= 1
                }
                if seconds == 0 {
                    quote = quotes.randomElement() ?? quotes[0]
                    step = 3
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
