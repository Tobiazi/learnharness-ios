import UIKit

/// Shown when the server page can't load, usually because Tailscale is off
/// or the macbook's service is down.
final class ErrorView: UIView {
    var onRetry: (() -> Void)?
    var onChangeServer: (() -> Void)?

    private let detail = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemBackground

        let title = UILabel()
        title.text = "Can't reach LearnHarness"
        title.font = .preferredFont(forTextStyle: .title2)
        title.adjustsFontForContentSizeCategory = true
        title.textAlignment = .center
        title.numberOfLines = 0

        detail.font = .preferredFont(forTextStyle: .body)
        detail.adjustsFontForContentSizeCategory = true
        detail.textColor = .secondaryLabel
        detail.textAlignment = .center
        detail.numberOfLines = 0

        var retryConfig = UIButton.Configuration.filled()
        retryConfig.title = "Try again"
        let retry = UIButton(configuration: retryConfig, primaryAction: UIAction { [weak self] _ in self?.onRetry?() })

        var changeConfig = UIButton.Configuration.plain()
        changeConfig.title = "Change server"
        let change = UIButton(configuration: changeConfig, primaryAction: UIAction { [weak self] _ in self?.onChangeServer?() })

        let stack = UIStackView(arrangedSubviews: [title, detail, retry, change])
        stack.axis = .vertical
        stack.spacing = 16
        stack.alignment = .center
        stack.setCustomSpacing(28, after: detail)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: safeAreaLayoutGuide.centerYAnchor),
            stack.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -32),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func show(message: String, server: URL?) {
        var lines = [message]
        if let server { lines.append(server.absoluteString) }
        lines.append("Check that Tailscale is connected on this phone.")
        detail.text = lines.joined(separator: "\n\n")
    }
}
