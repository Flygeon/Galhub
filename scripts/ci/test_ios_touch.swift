import Foundation

// 1792 x 828 landscape surface at 2x, with a centered 1280 x 720 game.
let viewport = CGRect(x: 80, y: 0, width: 736, height: 414)
var input = SiglusTouchInput()
func send(_ phase: SiglusTouchInput.Phase, _ x: CGFloat, _ y: CGFloat) {
    input.receive(phase, at: CGPoint(x: x, y: y), viewport: viewport, logical: (1280, 720))
}
func expect(_ phase: SiglusTouchInput.Phase, _ x: Int, _ y: Int, line: UInt = #line) {
    guard let e = input.nextFrame() else { fatalError("Missing event at \(line)") }
    precondition(e.phase == phase && Int(e.point.x.rounded()) == x && Int(e.point.y.rounded()) == y,
                 "Unexpected event \(e) at \(line)")
}

// A short tap, jitter on release and another tap before the display link runs.
send(.began, 448, 207)
send(.moved, 450, 205)
send(.ended, 451, 209)
send(.began, 758, 398)
send(.ended, 758, 398)
expect(.began, 640, 360)
expect(.ended, 640, 360)
expect(.began, 1179, 692)
expect(.ended, 1179, 692)
precondition(input.nextFrame() == nil)

// A stationary hold must not repeat. Dragging back to within the original
// jitter radius must still update the slider, including the final sample.
send(.began, 356, 134)
expect(.began, 480, 233)
precondition(input.nextFrame() == nil)
send(.moved, 355, 135)
precondition(input.nextFrame() == nil)
send(.moved, 320, 134)
send(.moved, 310, 134)
expect(.moved, 400, 233)
send(.moved, 354, 134)
expect(.moved, 477, 233)
send(.ended, 287, 134)
expect(.moved, 360, 233)
expect(.ended, 360, 233)

// An entire flick between ticks must include one move while held.
send(.began, 310, 134)
send(.ended, 379, 134)
expect(.began, 400, 233)
expect(.moved, 520, 233)
expect(.ended, 520, 233)

// Letterbox starts cannot enter the game, and leaving during a drag cancels.
for x: CGFloat in [0, 79, 816, 895] {
    send(.began, x, 207)
    send(.moved, 448, 207)
    send(.ended, 448, 207)
    precondition(input.nextFrame() == nil)
}
send(.began, 815.99, 413.99)
expect(.began, 1279, 719)
send(.ended, 817, 413)
expect(.cancelled, 1279, 719)

// Cancellation before delivery never decides. Cancelling a delivered contact
// must survive a new tap in the same frame without stealing its release.
send(.began, 80, 0)
send(.cancelled, 80, 0)
precondition(input.nextFrame() == nil)
send(.began, 80, 0)
expect(.began, 0, 0)
send(.cancelled, 80, 0)
send(.began, 448, 207)
send(.ended, 448, 207)
expect(.cancelled, 0, 0)
expect(.began, 640, 360)
expect(.ended, 640, 360)

// Background, layout and modal resets discard queued contacts and release
// only an already delivered press. Late UIKit callbacks cannot resubmit it.
send(.began, 310, 134)
expect(.began, 400, 233)
send(.ended, 310, 134)
send(.began, 448, 207)
precondition(input.reset()?.phase == .cancelled)
send(.ended, 448, 207)
precondition(input.nextFrame() == nil && input.reset() == nil)
print("Swift touch passed: short taps, jitter, consecutive buttons, holds, drag, flick, viewport, cancellation and reset")
