import SwiftUI
import UIKit

struct ForecastTimelineScrubber: UIViewRepresentable {
    let select: (CGFloat, CGFloat) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(select: select)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let coordinator = context.coordinator

        let pan = UIPanGestureRecognizer(target: coordinator, action: #selector(Coordinator.selectLocation))
        pan.maximumNumberOfTouches = 1
        pan.delegate = coordinator
        view.addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: coordinator, action: #selector(Coordinator.selectLocation))
        tap.require(toFail: pan)
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.select = select
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var select: (CGFloat, CGFloat) -> Void

        init(select: @escaping (CGFloat, CGFloat) -> Void) {
            self.select = select
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }

        func gestureRecognizer(
            _ gesture: UIGestureRecognizer,
            shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            // Let the page pan wait for the scrubber to reject a vertical swipe.
            guard let scrollView = other.view as? UIScrollView else { return false }
            return other === scrollView.panGestureRecognizer
        }

        @objc func selectLocation(_ gesture: UIGestureRecognizer) {
            guard let view = gesture.view, view.bounds.width > 0 else { return }
            switch gesture.state {
            case .began, .changed, .ended:
                let x = gesture.location(in: view).x
                select(min(max(x, 0), view.bounds.width), view.bounds.width)
            default:
                break
            }
        }
    }
}
