// Optional, session-only native messaging host. No network or disk access.
import Foundation
let channel=Notification.Name("local.studycountdown.focus")
let handle=DistributedNotificationCenter.default().addObserver(forName:channel,object:nil,queue:.main) { note in
    guard let id=note.object as? String, id=="off" || UUID(uuidString:id) != nil,
          let data=try? JSONEncoder().encode(id) else{return}
    var size=UInt32(data.count).littleEndian
    let message=Data(bytes:&size,count:4)+data
    do {try FileHandle.standardOutput.write(contentsOf:message)} catch {exit(0)}
}
// Native messaging frames can be split or coalesced on the pipe.
var pending=Data()
FileHandle.standardInput.readabilityHandler={ fd in
    let chunk=fd.availableData
    if chunk.isEmpty {exit(0)}
    DispatchQueue.main.async {
        pending.append(chunk)
        while pending.count >= 4 {
            let size=Int(pending.withUnsafeBytes { $0.loadUnaligned(as:UInt32.self).littleEndian })
            guard size<=128 else {exit(1)}
            if pending.count < 4+size {return}
            let data=pending.dropFirst(4).prefix(size)
            pending.removeFirst(4+size)
            if let id=try? JSONDecoder().decode(String.self,from:data), UUID(uuidString:id) != nil {
                DistributedNotificationCenter.default().postNotificationName(.init("local.studycountdown.focus.ready"),object:id,userInfo:nil,deliverImmediately:true)
            }
        }
    }
}
RunLoop.main.run()
