import Foundation

private var assertions = 0

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    assertions += 1
    guard condition() else {
        FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
        exit(1)
    }
}

private func advance(_ seconds: TimeInterval) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
}

let center = StudioActivityCenter(duration: 60)
expect(center.snapshot.phase == .idle, "initial state is idle")
expect(center.snapshot.remaining == 60, "initial duration is 60 seconds")
expect(center.snapshot.progress == 0, "initial progress is zero")

var receivedRunningState = false
let observer = NotificationCenter.default.addObserver(
    forName: .studioActivityDidChange, object: nil, queue: nil
) { notification in
    if let snapshot = notification.object as? StudioActivitySnapshot, snapshot.phase == .running {
        receivedRunningState = true
    }
}

center.play()
expect(center.snapshot.phase == .running, "play starts the activity")
advance(0.35)
expect(center.snapshot.remaining < 60 && center.snapshot.remaining > 57, "running time decreases")
expect(center.snapshot.progress > 0 && center.snapshot.progress < 0.1, "progress reflects elapsed time")
expect(receivedRunningState, "state changes publish real snapshots")

center.pause()
let pausedRemaining = center.snapshot.remaining
expect(center.snapshot.phase == .paused, "pause stops at the current position")
advance(0.3)
expect(center.snapshot.remaining == pausedRemaining, "paused time does not decrease")

center.play()
expect(center.snapshot.phase == .running, "play resumes a paused activity")
expect(center.snapshot.remaining <= pausedRemaining, "resume preserves the paused position")
advance(0.25)
expect(center.snapshot.remaining < pausedRemaining, "resumed time decreases")

center.restart()
expect(center.snapshot.phase == .running, "restart starts immediately")
expect(center.snapshot.remaining == 60, "restart restores the full duration")
center.stop()
expect(center.snapshot.phase == .idle, "stop returns to idle")
expect(center.snapshot.remaining == 60, "stop clears elapsed time")

let completion = StudioActivityCenter(duration: 1)
completion.play()
advance(1.35)
expect(completion.snapshot.phase == .finished, "a real timer reaches finished")
expect(completion.snapshot.remaining == 0, "completed activity has zero time left")
expect(completion.snapshot.progress == 1, "completed activity has full progress")
completion.toggle()
expect(completion.snapshot.phase == .running, "finished activity can start again")
expect(completion.snapshot.remaining == 1, "restarting after completion resets the duration")
completion.stop()

NotificationCenter.default.removeObserver(observer)
print("PASS: \(assertions) StudioActivityCenter assertions")
