import AVKit
import UIKit

/// Abre o player nativo do iOS em tela cheia (com AirPlay e Picture in Picture).
@MainActor
enum Player {
    private static var statusObservation: NSKeyValueObservation?

    static func play(_ item: PlayableItem) {
        guard let presenter = topViewController() else { return }

        let playerItem = AVPlayerItem(url: item.url)
        let player = AVPlayer(playerItem: playerItem)
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = true
        controller.canStartPictureInPictureAutomaticallyFromInline = true
        controller.modalPresentationStyle = .fullScreen

        statusObservation = playerItem.observe(\.status, options: [.new]) { [weak controller] observed, _ in
            guard observed.status == .failed else { return }
            let detail = observed.error?.localizedDescription ?? "Erro desconhecido"
            Task { @MainActor in
                guard let controller else { return }
                showError(on: controller, detail: detail, url: item.url)
            }
        }

        presenter.present(controller, animated: true) {
            player.play()
        }
    }

    /// Envia o link para o VLC (útil para formatos que o player do iPhone não abre, como MKV).
    static func openInVLC(_ url: URL) {
        let encoded = url.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? url.absoluteString
        guard let vlcURL = URL(string: "vlc-x-callback://x-callback-url/stream?url=\(encoded)") else { return }
        UIApplication.shared.open(vlcURL) { opened in
            if !opened, let appStore = URL(string: "https://apps.apple.com/app/id650377962") {
                UIApplication.shared.open(appStore)
            }
        }
    }

    private static func showError(on controller: UIViewController, detail: String, url: URL) {
        let alert = UIAlertController(
            title: "Não foi possível reproduzir",
            message: "O canal pode estar fora do ar ou em um formato que o player do iPhone não suporta (ex.: MKV, AVI).\n\n\(detail)",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "Abrir no VLC", style: .default) { _ in
            controller.presentingViewController?.dismiss(animated: true) { openInVLC(url) }
        })
        alert.addAction(UIAlertAction(title: "Fechar", style: .cancel) { _ in
            controller.presentingViewController?.dismiss(animated: true)
        })
        controller.present(alert, animated: true)
    }

    private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
