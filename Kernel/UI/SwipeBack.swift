import UIKit

/// Wischen vom linken Rand führt zurück, auch wenn die Ansicht die Navigationsleiste
/// ausblendet (`.toolbar(.hidden, for: .navigationBar)`). Ohne eigenen Delegate schaltet
/// UIKit die Geste in diesem Fall ab.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    /// Nur, wenn es eine Ansicht gibt, zu der zurückgegangen werden kann; sonst hängt
    /// die Navigation nach einem Wisch auf der ersten Seite.
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        gestureRecognizer === interactivePopGestureRecognizer ? viewControllers.count > 1 : true
    }
}
