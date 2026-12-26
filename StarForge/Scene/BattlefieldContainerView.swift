import SwiftUI
import SpriteKit
import UIKit

struct BattlefieldContainerView: UIViewControllerRepresentable {
    let engine: RTSGameEngine
    let scene: BattlefieldScene

    func makeUIViewController(context: Context) -> BattlefieldHostController {
        BattlefieldHostController(engine: engine, scene: scene)
    }

    func updateUIViewController(_ uiViewController: BattlefieldHostController, context: Context) {
        // Scene ticks autonomously via SKView display link
    }
}

final class BattlefieldHostController: UIViewController, UIGestureRecognizerDelegate {
    private let engine: RTSGameEngine
    private let scene: BattlefieldScene
    private var skView: SKView!
    private var dragStartPoint: CGPoint?

    init(engine: RTSGameEngine, scene: BattlefieldScene) {
        self.engine = engine
        self.scene = scene
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeFirstResponder: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        skView = SKView(frame: view.bounds)
        skView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        skView.ignoresSiblingOrder = true
        skView.preferredFramesPerSecond = 60
        skView.isMultipleTouchEnabled = true
        view.addSubview(skView)

        scene.size = view.bounds.size
        skView.presentScene(scene)

        setupGestures()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        becomeFirstResponder()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if scene.size != view.bounds.size && view.bounds.width > 10 && view.bounds.height > 10 {
            scene.size = view.bounds.size
        }
    }

    // MARK: - Multi-Touch iPad & iPhone Gestures

    private func setupGestures() {
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(onDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.delegate = self

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(onSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.require(toFail: doubleTap)
        singleTap.delegate = self

        let oneFingerPan = UIPanGestureRecognizer(target: self, action: #selector(onOneFingerPan(_:)))
        oneFingerPan.minimumNumberOfTouches = 1
        oneFingerPan.maximumNumberOfTouches = 1
        oneFingerPan.delegate = self

        let twoFingerPan = UIPanGestureRecognizer(target: self, action: #selector(onTwoFingerPan(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        twoFingerPan.delegate = self

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(onPinch(_:)))
        pinch.delegate = self

        skView.addGestureRecognizer(doubleTap)
        skView.addGestureRecognizer(singleTap)
        skView.addGestureRecognizer(oneFingerPan)
        skView.addGestureRecognizer(twoFingerPan)
        skView.addGestureRecognizer(pinch)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // Allow simultaneous two-finger pan and pinch-to-zoom!
        if (gestureRecognizer is UIPinchGestureRecognizer && otherGestureRecognizer is UIPanGestureRecognizer) ||
           (gestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer is UIPinchGestureRecognizer) {
            return true
        }
        return false
    }

    @objc private func onSingleTap(_ gr: UITapGestureRecognizer) {
        scene.handleSingleTap(atViewPoint: gr.location(in: skView))
    }

    @objc private func onDoubleTap(_ gr: UITapGestureRecognizer) {
        scene.handleDoubleTap(atViewPoint: gr.location(in: skView))
    }

    @objc private func onOneFingerPan(_ gr: UIPanGestureRecognizer) {
        let pt = gr.location(in: skView)
        let translation = gr.translation(in: skView)

        if case .buildPlacement = engine.commandMode {
            switch gr.state {
            case .began, .changed:
                scene.updateBuildGhostHover(atViewPoint: pt)
            case .ended:
                scene.handleSingleTap(atViewPoint: pt)
                scene.updateBuildGhostHover(atViewPoint: nil)
            default:
                scene.updateBuildGhostHover(atViewPoint: nil)
            }
            return
        }

        if engine.boxSelectToolActive {
            switch gr.state {
            case .began:
                dragStartPoint = pt
                scene.updateSelectionMarquee(startViewPt: pt, currentViewPt: pt)
            case .changed:
                if let start = dragStartPoint {
                    scene.updateSelectionMarquee(startViewPt: start, currentViewPt: pt)
                }
            case .ended:
                if let start = dragStartPoint {
                    scene.finishSelectionMarquee(startViewPt: start, endViewPt: pt)
                }
                dragStartPoint = nil
            default:
                dragStartPoint = nil
            }
        } else {
            scene.panCamera(screenDelta: translation)
            gr.setTranslation(.zero, in: skView)
        }
    }

    @objc private func onTwoFingerPan(_ gr: UIPanGestureRecognizer) {
        scene.panCamera(screenDelta: gr.translation(in: skView))
        gr.setTranslation(.zero, in: skView)
    }

    @objc private func onPinch(_ gr: UIPinchGestureRecognizer) {
        let scale = gr.scale
        gr.scale = 1.0
        scene.zoomCamera(scaleFactor: scale)
    }

    // MARK: - iPad External Keyboard Shortcuts (Magic Keyboard / Bluetooth)

    override var keyCommands: [UIKeyCommand]? {
        let cmds: [UIKeyCommand] = [
            UIKeyCommand(input: "a", modifierFlags: [], action: #selector(keyAttackMove)),
            UIKeyCommand(input: "s", modifierFlags: [], action: #selector(keyStop)),
            UIKeyCommand(input: "h", modifierFlags: [], action: #selector(keyHold)),
            UIKeyCommand(input: "p", modifierFlags: [], action: #selector(keyPatrol)),
            UIKeyCommand(input: "b", modifierFlags: [], action: #selector(keyBuildBasic)),
            UIKeyCommand(input: "v", modifierFlags: [], action: #selector(keyBuildAdv)),
            UIKeyCommand(input: " ", modifierFlags: [], action: #selector(keyJumpAlert)),
            UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(keyEscape)),
            UIKeyCommand(input: "1", modifierFlags: [], action: #selector(keyGroup1)),
            UIKeyCommand(input: "2", modifierFlags: [], action: #selector(keyGroup2)),
            UIKeyCommand(input: "3", modifierFlags: [], action: #selector(keyGroup3)),
            UIKeyCommand(input: "4", modifierFlags: [], action: #selector(keyGroup4)),
            UIKeyCommand(input: "1", modifierFlags: [.command], action: #selector(keyBind1)),
            UIKeyCommand(input: "2", modifierFlags: [.command], action: #selector(keyBind2)),
            UIKeyCommand(input: "3", modifierFlags: [.command], action: #selector(keyBind3)),
            UIKeyCommand(input: "4", modifierFlags: [.command], action: #selector(keyBind4)),
            UIKeyCommand(input: "f", modifierFlags: [.command], action: #selector(keyAllArmy))
        ]
        if #available(iOS 15.0, *) {
            for c in cmds { c.wantsPriorityOverSystemBehavior = true }
        }
        return cmds
    }

    @objc private func keyAttackMove() { engine.commandMode = .attackMove }
    @objc private func keyStop()       { engine.issueStopSelected() }
    @objc private func keyHold()       { engine.issueHoldPositionSelected() }
    @objc private func keyPatrol()     { engine.commandMode = .patrol }
    @objc private func keyBuildBasic() { engine.commandPage = .buildBasic }
    @objc private func keyBuildAdv()   { engine.commandPage = .buildAdvanced }
    @objc private func keyJumpAlert()  { engine.focusLastAlert() }
    @objc private func keyEscape()     { engine.commandMode = .normal; engine.commandPage = .main }
    @objc private func keyAllArmy()    { engine.selectAllArmy() }
    @objc private func keyGroup1()     { engine.recallControlGroup(1, focusCamera: false) }
    @objc private func keyGroup2()     { engine.recallControlGroup(2, focusCamera: false) }
    @objc private func keyGroup3()     { engine.recallControlGroup(3, focusCamera: false) }
    @objc private func keyGroup4()     { engine.recallControlGroup(4, focusCamera: false) }
    @objc private func keyBind1()      { engine.bindControlGroup(1) }
    @objc private func keyBind2()      { engine.bindControlGroup(2) }
    @objc private func keyBind3()      { engine.bindControlGroup(3) }
    @objc private func keyBind4()      { engine.bindControlGroup(4) }
}
