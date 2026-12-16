import SwiftUI
import UIKit

struct AirPlayerContainer: UIViewControllerRepresentable {
    let game: GameEntry
    let onExit: () -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        let root = URL(fileURLWithPath: game.rootPath, isDirectory: true)
        let saves = root.appendingPathComponent("SAVEDATA", isDirectory: true)
        guard let player = AirPlayer(
            folder: root,
            entry: "AIR.exe",
            saves: saves,
            size: 115,
            fps: 60,
            cacheMB: 256
        ) else {
            return AirLaunchErrorController(onExit: onExit)
        }
        player.finished = onExit
        return player
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

private final class AirLaunchErrorController: UIViewController {
    private let onExit: () -> Void

    init(onExit: @escaping () -> Void) {
        self.onExit = onExit
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is unsupported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        let message = UILabel()
        message.text = "无法启动 AIR。请检查 AIR.exe 与 files 下的游戏资源。"
        message.textColor = .white
        message.textAlignment = .center
        message.numberOfLines = 0

        let back = UIButton(type: .system)
        back.setTitle("返回 Galhub", for: .normal)
        back.addAction(UIAction { [onExit] _ in onExit() }, for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [message, back])
        stack.axis = .vertical
        stack.spacing = 16
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -24),
        ])
    }
}
