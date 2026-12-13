import Cocoa

MRMediaRemoteRegisterForNowPlayingNotifications(DispatchQueue.main)
MRMediaRemoteGetNowPlayingInfo(DispatchQueue.main) { information in
    let values = information as NSDictionary? ?? [:]
    for key in values.allKeys.compactMap({ $0 as? String }).sorted() {
        guard let value = values[key] else { continue }
        if let data = value as? Data {
            print("\(key)=Data(\(data.count) bytes)")
        } else {
            print("\(key)=\(value)")
        }
    }
    MRMediaRemoteGetNowPlayingApplicationIsPlaying(DispatchQueue.main) { playing in
        print("ApplicationIsPlaying=\(playing)")
        MRMediaRemoteGetNowPlayingApplicationPID(DispatchQueue.main) { pid in
            print("ApplicationPID=\(pid)")
            exit(0)
        }
    }
}
RunLoop.main.run()
