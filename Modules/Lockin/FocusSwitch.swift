import SwiftUI

struct FocusSwitch: View {
    let locked:Bool
    let action:()->Void
    var body:some View {
        Button(action:action) {
            VStack(spacing:0) {
                symbol("lock.fill",selected:locked)
                VStack(spacing:2) {
                    ForEach(0..<3,id:\.self) { _ in
                        Capsule().fill(.black.opacity(0.52)).frame(width:22,height:1.2)
                            .shadow(color:.white.opacity(0.26),radius:0,y:0.8)
                    }
                }
                symbol("lock.open.fill",selected:!locked)
            }.frame(width:53,height:99)
        }
        .buttonStyle(RockerStyle(locked:locked))
        .accessibilityLabel(locked ? "解除专注":"开始专注")
        .accessibilityValue(locked ? "已锁定":"未锁定")
    }
    private func symbol(_ name:String,selected:Bool)->some View {
        Image(systemName:name).font(.system(size:15,weight:.medium))
            .foregroundStyle(.white.opacity(selected ? 1:0.55))
            .shadow(color:.black.opacity(0.55),radius:0,y:-0.7)
            .frame(maxHeight:.infinity)
    }
}

private struct RockerStyle:ButtonStyle {
    let locked:Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration)->some View {
        let tilt:Double=configuration.isPressed ? 0 : locked ? 1:-1
        let key=RoundedRectangle(cornerRadius:8,style:.continuous)
        let socket=RoundedRectangle(cornerRadius:11,style:.continuous)
        ZStack {
            socket.fill(keyGradient(0.06,0.16))
                .overlay(socket.strokeBorder(.black.opacity(0.5),lineWidth:1))
                .shadow(color:.white.opacity(0.45),radius:0,y:1)
            key.fill(Color(white:0.105)).frame(width:53,height:101)
            configuration.label
                .background(LinearGradient(colors:[Color(white:0.34-tilt*0.09),Color(white:0.21),Color(white:0.19+tilt*0.09)],startPoint:.top,endPoint:.bottom),in:key)
                .overlay(key.strokeBorder(keyGradient(0.52,0.18),lineWidth:0.7))
                .rotation3DEffect(.degrees(tilt*10),axis:(x:1,y:0,z:0),perspective:0.32)
                .offset(y:-tilt*2.3)
        }.frame(width:61,height:110).contentShape(socket)
         .animation(reduced ? nil:.easeOut(duration:0.13),value:tilt)
    }
}

struct FocusReadout:View {
    let seconds:Double
    let duration:Double
    let status:String
    let locked:Bool
    @Environment(\.colorScheme) private var scheme
    var body:some View {
        let dark=scheme == .dark
        let ink=dark ? Color(red:0.88,green:0.92,blue:0.88):Color(red:0.12,green:0.15,blue:0.13)
        let glass=RoundedRectangle(cornerRadius:9,style:.continuous)
        let lcd=dark ? Color(red:0.11,green:0.13,blue:0.12):Color(red:0.81,green:0.84,blue:0.79)
        VStack(spacing:1) {
            HStack(spacing:5) {
                Circle().fill(ink.opacity(locked ? 1:0.32)).frame(width:6,height:6)
                Text("FOCUS").tracking(1.25)
                Spacer()
                Text(status).lineLimit(1).minimumScaleFactor(0.75)
            }.font(.system(size:10,weight:.semibold)).foregroundStyle(ink.opacity(0.8))
            RollingDigits(value:RollingDigits.clock(seconds,.compact),size:52)
                .foregroundStyle(ink).frame(maxWidth:.infinity).frame(height:62)
            HStack(spacing:2) {
                ForEach(0..<36,id:\.self) { i in
                    Rectangle().fill(ink.opacity(Double(i)*duration < seconds*36 ? 0.75:0.13))
                        .frame(height:i%5 == 0 ? 7:4)
                }
            }.accessibilityHidden(true)
        }.padding(.horizontal,14).frame(maxWidth:.infinity).frame(height:104)
         .background(lcd,in:glass)
         .overlay(glass.fill(LinearGradient(stops:[.init(color:.black.opacity(0.19),location:0),.init(color:.clear,location:0.09),.init(color:.white.opacity(0.045),location:1)],startPoint:.top,endPoint:.bottom)))
         .padding(3).background(keyGradient(0.09,0.27),in:RoundedRectangle(cornerRadius:12,style:.continuous))
         .shadow(color:.white.opacity(0.35),radius:0,y:1)
    }
}
