import SwiftUI
enum AvatarState { case listening, thinking, speaking, paused, offline }
struct AvatarView: View {
  @State var state: AvatarState = .paused
  var body: some View {
    ZStack { Color(red:0.024,green:0.024,blue:0.020).ignoresSafeArea()
      VStack { Text("Chyren").foregroundStyle(Color(red:0.961,green:0.718,blue:0))
        Text("\(state)").foregroundStyle(.white) } }
    .onTapGesture { /* tap = talk/pause */ }
  }
}
