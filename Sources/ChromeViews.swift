import UIKit

/// 首屏启动遮罩：加载 muse.ai 的时候显示。
final class SplashView: UIView {

    private let logoView = UIImageView()
    private let titleLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)

    init() {
        super.init(frame: .zero)
        backgroundColor = UIColor(named: "LaunchBackground") ?? .systemBackground

        logoView.image = UIImage(named: "Logo")
        logoView.contentMode = .scaleAspectFill
        logoView.clipsToBounds = true
        logoView.layer.cornerRadius = 20
        logoView.layer.cornerCurve = .continuous
        logoView.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = "Muse"
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        spinner.color = .secondaryLabel
        spinner.hidesWhenStopped = false
        spinner.startAnimating()
        spinner.translatesAutoresizingMaskIntoConstraints = false

        addSubview(logoView)
        addSubview(titleLabel)
        addSubview(spinner)

        NSLayoutConstraint.activate([
            logoView.centerXAnchor.constraint(equalTo: centerXAnchor),
            logoView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -44),
            logoView.widthAnchor.constraint(equalToConstant: 88),
            logoView.heightAnchor.constraint(equalToConstant: 88),

            titleLabel.topAnchor.constraint(equalTo: logoView.bottomAnchor, constant: 16),
            titleLabel.centerXAnchor.constraint(equalTo: centerXAnchor),

            spinner.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 22),
            spinner.centerXAnchor.constraint(equalTo: centerXAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// 加载失败时的提示页。
final class ErrorView: UIView {

    private let iconView = UIImageView()
    private let titleLabel = UILabel()
    private let messageLabel = UILabel()
    let retryButton = UIButton(type: .system)

    init() {
        super.init(frame: .zero)
        backgroundColor = .systemBackground

        let config = UIImage.SymbolConfiguration(pointSize: 40, weight: .regular)
        iconView.image = UIImage(systemName: "wifi.exclamationmark", withConfiguration: config)
        iconView.tintColor = .tertiaryLabel
        iconView.contentMode = .scaleAspectFit

        titleLabel.text = "页面打不开"
        titleLabel.font = .systemFont(ofSize: 19, weight: .semibold)
        titleLabel.textColor = .label
        titleLabel.textAlignment = .center

        messageLabel.font = .systemFont(ofSize: 14, weight: .regular)
        messageLabel.textColor = .secondaryLabel
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0

        var buttonConfig = UIButton.Configuration.filled()
        buttonConfig.title = "重试"
        buttonConfig.cornerStyle = .capsule
        buttonConfig.baseBackgroundColor = UIColor(named: "AccentColor") ?? .systemBlue
        buttonConfig.baseForegroundColor = .white
        buttonConfig.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 28, bottom: 10, trailing: 28)
        retryButton.configuration = buttonConfig

        let stack = UIStackView(arrangedSubviews: [iconView, titleLabel, messageLabel, retryButton])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        stack.setCustomSpacing(22, after: messageLabel)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -30),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor, constant: 32),
            stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -32),
            messageLabel.widthAnchor.constraint(lessThanOrEqualToConstant: 300)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(message: String) {
        messageLabel.text = message
    }
}

/// 轻提示，例如“已保存到文件”。
final class ToastView: UIView {

    private let label = UILabel()

    init(text: String) {
        super.init(frame: .zero)

        let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThickMaterial))
        blur.layer.cornerRadius = 18
        blur.layer.cornerCurve = .continuous
        blur.clipsToBounds = true
        blur.translatesAutoresizingMaskIntoConstraints = false
        addSubview(blur)

        label.text = text
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .label
        label.numberOfLines = 0
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        blur.contentView.addSubview(label)

        NSLayoutConstraint.activate([
            blur.topAnchor.constraint(equalTo: topAnchor),
            blur.bottomAnchor.constraint(equalTo: bottomAnchor),
            blur.leadingAnchor.constraint(equalTo: leadingAnchor),
            blur.trailingAnchor.constraint(equalTo: trailingAnchor),

            label.topAnchor.constraint(equalTo: blur.contentView.topAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: blur.contentView.bottomAnchor, constant: -10),
            label.leadingAnchor.constraint(equalTo: blur.contentView.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: blur.contentView.trailingAnchor, constant: -16)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
