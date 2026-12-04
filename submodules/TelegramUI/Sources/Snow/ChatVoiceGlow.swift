import Foundation
import UIKit
import AsyncDisplayKit
import Display
import AccountContext
import ChatPresentationInterfaceState
import SnowGolos
import SnowSettings

extension ChatControllerNode {
    func snowGlow(layout: ContainerViewLayout, panelTop: CGFloat, transition: ContainedViewLayoutTransition) {
        var recorder: ManagedAudioRecorder?
        if SnowSettings.shared.voiceScreen, case let .audio(current, _)? = self.chatPresentationInterfaceState.inputTextPanelState.mediaRecordingState {
            recorder = current
        }

        if let current = self.snowGlowView, recorder == nil || self.snowGlowRecorder !== recorder {
            self.snowGlowView = nil
            self.snowGlowRecorder = nil
            if recorder == nil {
                current.animateOut(completion: { [weak current] in
                    current?.removeFromSuperview()
                })
            } else {
                current.teardown()
                current.removeFromSuperview()
            }
        }
        guard let recorder else { return }

        let glow: GolosGlow
        var isNew = false
        if let current = self.snowGlowView {
            glow = current
        } else {
            isNew = true
            glow = GolosGlow(level: recorder.micLevel)
            self.snowGlowView = glow
            self.snowGlowRecorder = recorder
            self.wrappingNode.contentNode.view.insertSubview(glow, belowSubview: self.inputPanelContainerNode.view)
        }

        let top = max(0.0, panelTop - 220.0)
        let frame = CGRect(x: 0.0, y: top, width: layout.size.width, height: max(0.0, layout.size.height - top))
        if isNew {
            glow.frame = frame
        } else {
            transition.updateFrame(view: glow, frame: frame)
        }
        glow.update(size: frame.size, accent: self.chatPresentationInterfaceState.theme.list.itemAccentColor)
        if isNew {
            glow.animateIn()
        }
    }
}
