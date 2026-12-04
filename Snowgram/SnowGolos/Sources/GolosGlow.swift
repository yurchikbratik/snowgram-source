/*
██╗░░░██╗██╗░░░██╗██████╗░░█████╗░██╗░░██╗██╗██╗░░██╗██████╗░██████╗░░█████╗░████████╗██╗██╗░░██╗
╚██╗░██╔╝██║░░░██║██╔══██╗██╔══██╗██║░░██║██║██║░██╔╝██╔══██╗██╔══██╗██╔══██╗╚══██╔══╝██║██║░██╔╝
░╚████╔╝░██║░░░██║██████╔╝██║░░╚═╝███████║██║█████═╝░██████╦╝██████╔╝███████║░░░██║░░░██║█████═╝░
░░╚██╔╝░░██║░░░██║██╔══██╗██║░░██╗██╔══██║██║██╔═██╗░██╔══██╗██╔══██╗██╔══██║░░░██║░░░██║██╔═██╗░
░░░██║░░░╚██████╔╝██║░░██║╚█████╔╝██║░░██║██║██║░╚██╗██████╦╝██║░░██║██║░░██║░░░██║░░░██║██║░╚██╗
░░░╚═╝░░░░╚═════╝░╚═╝░░╚═╝░╚════╝░╚═╝░░╚═╝╚═╝╚═╝░░╚═╝╚═════╝░╚═╝░░╚═╝╚═╝░░╚═╝░░░╚═╝░░░╚═╝╚═╝░░╚═╝
*/
import Foundation
import UIKit
import SwiftSignalKit

private func blobImage(_ color: UIColor) -> UIImage {
    let side: CGFloat = 256.0
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1.0
    format.opaque = false
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
        let colors = [color.withAlphaComponent(0.85).cgColor, color.withAlphaComponent(0.35).cgColor, color.withAlphaComponent(0.0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.0, 0.5, 1.0]) else { return }
        let c = CGPoint(x: side * 0.5, y: side * 0.5)
        ctx.cgContext.drawRadialGradient(gradient, startCenter: c, startRadius: 0.0, endCenter: c, endRadius: side * 0.5, options: [])
    }
}

private func mix(_ a: UIColor, _ b: UIColor, _ t: CGFloat) -> UIColor {
    var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
    var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
    guard a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1), b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else { return a }
    return UIColor(red: r1 + (r2 - r1) * t, green: g1 + (g2 - g1) * t, blue: b1 + (b2 - b1) * t, alpha: 1.0)
}

private final class GlowTarget {
    private weak var view: GolosGlow?

    init(_ view: GolosGlow) {
        self.view = view
    }

    @objc func tick(_ link: CADisplayLink) {
        view?.tick(link)
    }
}

public final class GolosGlow: UIView {
    private struct Blob {
        let layer = CALayer()
        let color: UIColor
        let radius: CGFloat
        let anchorX: CGFloat
        let speedX: CGFloat
        let speedY: CGFloat
        let phase: CGFloat
        let gain: CGFloat
    }

    private let base = CAGradientLayer()
    private let fade = CAGradientLayer()
    private var blobs: [Blob] = []
    private var link: CADisplayLink?
    private var accent: UIColor?
    private var size = CGSize()

    private var target: CGFloat = 0.0
    private var level: CGFloat = 0.0
    private var time: CGFloat = 0.0
    private var lastStamp: CFTimeInterval = 0.0
    private var lastLevel: CFTimeInterval = 0.0

    private let levelDisposable = MetaDisposable()

    public init(level: Signal<Float, NoError>) {
        super.init(frame: CGRect())

        isUserInteractionEnabled = false
        clipsToBounds = true
        alpha = 0.0

        base.startPoint = CGPoint(x: 0.5, y: 1.0)
        base.endPoint = CGPoint(x: 0.5, y: 0.0)
        base.locations = [0.0, 1.0]
        layer.addSublayer(base)

        fade.startPoint = CGPoint(x: 0.5, y: 0.0)
        fade.endPoint = CGPoint(x: 0.5, y: 1.0)
        fade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor, UIColor.black.cgColor]
        fade.locations = [0.0, 0.55, 1.0]
        layer.mask = fade

        levelDisposable.set((level
        |> deliverOnMainQueue).startStrict(next: { [weak self] v in
            self?.target = CGFloat(min(1.0, max(0.0, v / 3.0)))
            self?.lastLevel = CACurrentMediaTime()
        }))
    }

    required init?(coder: NSCoder) {
        fatalError()
    }

    deinit {
        levelDisposable.dispose()
        link?.invalidate()
    }

    public func update(size: CGSize, accent: UIColor) {
        self.size = size
        if blobs.isEmpty || self.accent != accent {
            self.accent = accent
            rebuild(accent)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = CGRect(origin: CGPoint(), size: size)
        fade.frame = base.frame
        CATransaction.commit()
        render()
    }

    private func rebuild(_ accent: UIColor) {
        blobs.forEach { $0.layer.removeFromSuperlayer() }
        let light = mix(accent, .white, 0.3)
        let deep = mix(accent, .black, 0.2)
        base.colors = [accent.withAlphaComponent(0.18).cgColor, accent.withAlphaComponent(0.0).cgColor]
        blobs = [
            Blob(color: light, radius: 150.0, anchorX: 0.25, speedX: 0.31, speedY: 0.47, phase: 0.0, gain: 1.0),
            Blob(color: accent, radius: 170.0, anchorX: 0.55, speedX: 0.23, speedY: 0.39, phase: 2.1, gain: 0.8),
            Blob(color: deep, radius: 140.0, anchorX: 0.85, speedX: 0.37, speedY: 0.53, phase: 4.2, gain: 1.1)
        ]
        for b in blobs {
            b.layer.contents = blobImage(b.color).cgImage
            b.layer.bounds = CGRect(origin: CGPoint(), size: CGSize(width: b.radius * 2.0, height: b.radius * 2.0))
            layer.addSublayer(b.layer)
        }
    }

    public func animateIn() {
        startLink()
        UIView.animate(withDuration: 0.4, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            self.alpha = 1.0
        })
    }

    public func animateOut(completion: @escaping () -> Void) {
        levelDisposable.set(nil)
        target = 0.0
        UIView.animate(withDuration: 0.3, delay: 0.0, options: [.beginFromCurrentState, .allowUserInteraction], animations: {
            self.alpha = 0.0
        }, completion: { [weak self] _ in
            self?.stopLink()
            completion()
        })
    }

    public func teardown() {
        levelDisposable.set(nil)
        stopLink()
    }

    private func startLink() {
        if link != nil { return }
        lastStamp = 0.0
        let l = CADisplayLink(target: GlowTarget(self), selector: #selector(GlowTarget.tick(_:)))
        l.preferredFramesPerSecond = 60
        l.add(to: .main, forMode: .common)
        link = l
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
    }

    fileprivate func tick(_ l: CADisplayLink) {
        let dt = lastStamp == 0.0 ? 1.0 / 60.0 : min(0.1, l.timestamp - lastStamp)
        lastStamp = l.timestamp
        time += CGFloat(dt)
        if l.timestamp - lastLevel > 0.3 { target = 0.0 }
        let rate: CGFloat = target > level ? 14.0 : 4.0
        level += (target - level) * min(1.0, rate * CGFloat(dt))
        render()
    }

    private func render() {
        if size.width <= 0.0 || blobs.isEmpty { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.opacity = Float(0.4 + level * 0.3)
        for b in blobs {
            let swing = size.width * 0.18
            let x = size.width * b.anchorX + sin(time * b.speedX * 2.0 + b.phase) * swing
            let lift = (sin(time * b.speedY * 2.0 + b.phase) * 0.5 + 0.5) * 20.0 + level * 30.0 * b.gain
            b.layer.position = CGPoint(x: x, y: size.height - 10.0 - lift + b.radius * 0.35)
            let scale = 0.8 + level * 0.25 * b.gain + sin(time * b.speedX * 3.0 + b.phase) * 0.04
            b.layer.transform = CATransform3DMakeScale(scale, scale, 1.0)
            b.layer.opacity = Float(min(0.7, 0.3 + level * 0.35 * b.gain))
        }
        CATransaction.commit()
    }
}
