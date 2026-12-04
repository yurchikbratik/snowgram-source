import Foundation
import UIKit
import Display
import AsyncDisplayKit
import SwiftSignalKit
import TelegramPresentationData
import ItemListUI
import AccountContext
import TextFormat
import TextNodeWithEntities

final class NastrPodpisItem: ListViewItem, ItemListItem {
    let context: AccountContext
    let theme: PresentationTheme
    let text: NSAttributedString
    let sectionId: ItemListSectionId
    let openUrl: (String) -> Void
    let isAlwaysPlain: Bool = true

    init(context: AccountContext, theme: PresentationTheme, text: NSAttributedString, sectionId: ItemListSectionId, openUrl: @escaping (String) -> Void) {
        self.context = context
        self.theme = theme
        self.text = text
        self.sectionId = sectionId
        self.openUrl = openUrl
    }

    func nodeConfiguredForParams(async: @escaping (@escaping () -> Void) -> Void, params: ListViewItemLayoutParams, synchronousLoads: Bool, neighbors: ListViewItemNeighbors, completion: @escaping (ListViewItemNode, @escaping () -> (Signal<Void, NoError>?, (ListViewItemApply) -> Void)) -> Void) {
        async {
            let node = NastrPodpisItemNode()
            let (layout, apply) = node.asyncLayout()(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))

            node.contentSize = layout.contentSize
            node.insets = layout.insets

            Queue.mainQueue().async {
                completion(node, {
                    return (nil, { _ in apply() })
                })
            }
        }
    }

    func updateNode(async: @escaping (@escaping () -> Void) -> Void, node: @escaping () -> ListViewItemNode, params: ListViewItemLayoutParams, neighbors: ListViewItemNeighbors, animation: ListViewItemUpdateAnimation, completion: @escaping (ListViewItemNodeLayout, @escaping (ListViewItemApply) -> Void) -> Void) {
        Queue.mainQueue().async {
            guard let nodeValue = node() as? NastrPodpisItemNode else {
                assertionFailure()
                return
            }
            let makeLayout = nodeValue.asyncLayout()
            async {
                let (layout, apply) = makeLayout(self, params, itemListNeighbors(item: self, topFacet: neighbors.previous?.base(ItemListNeighborFacet.self), bottomFacet: neighbors.next?.base(ItemListNeighborFacet.self)))
                Queue.mainQueue().async {
                    completion(layout, { _ in
                        apply()
                    })
                }
            }
        }
    }
}

final class NastrPodpisItemNode: ListViewItemNode {
    private let textNode: TextNodeWithEntities
    private var item: NastrPodpisItem?

    init() {
        self.textNode = TextNodeWithEntities()
        self.textNode.textNode.isUserInteractionEnabled = false
        self.textNode.textNode.contentsScale = UIScreen.main.scale

        super.init(layerBacked: false)

        self.textNode.visibilityRect = CGRect(origin: CGPoint(x: -1000.0, y: -1000.0), size: CGSize(width: 10000.0, height: 10000.0))
        self.addSubnode(self.textNode.textNode)
    }

    override func didLoad() {
        super.didLoad()

        self.view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(self.tapGesture(_:))))
    }

    @objc private func tapGesture(_ recognizer: UITapGestureRecognizer) {
        guard case .ended = recognizer.state, let item = self.item else {
            return
        }
        let location = recognizer.location(in: self.view)
        let frame = self.textNode.textNode.frame
        if !frame.contains(location) {
            return
        }
        if let (_, attributes) = self.textNode.textNode.attributesAtPoint(CGPoint(x: location.x - frame.minX, y: location.y - frame.minY)), let url = attributes[NSAttributedString.Key(rawValue: TelegramTextAttributes.URL)] as? String {
            item.openUrl(url)
        }
    }

    func asyncLayout() -> (_ item: NastrPodpisItem, _ params: ListViewItemLayoutParams, _ neighbors: ItemListNeighbors) -> (ListViewItemNodeLayout, () -> Void) {
        let makeTextLayout = TextNodeWithEntities.asyncLayout(self.textNode)

        return { [weak self] item, params, neighbors in
            let sideInset: CGFloat = 15.0
            let topInset: CGFloat = 7.0
            let bottomInset: CGFloat = 7.0

            let (textLayout, textApply) = makeTextLayout(TextNodeLayoutArguments(attributedString: item.text, backgroundColor: nil, maximumNumberOfLines: 0, truncationType: .end, constrainedSize: CGSize(width: params.width - sideInset * 2.0 - params.leftInset - params.rightInset, height: CGFloat.greatestFiniteMagnitude), alignment: .center, cutout: nil, insets: UIEdgeInsets()))

            let contentSize = CGSize(width: params.width, height: textLayout.size.height + topInset + bottomInset)
            let layout = ListViewItemNodeLayout(contentSize: contentSize, insets: itemListNeighborsGroupedInsets(neighbors, params))

            return (layout, {
                guard let strongSelf = self else {
                    return
                }
                strongSelf.item = item
                let _ = textApply(TextNodeWithEntities.Arguments(
                    context: item.context,
                    cache: item.context.animationCache,
                    renderer: item.context.animationRenderer,
                    placeholderColor: item.theme.list.mediaPlaceholderColor,
                    attemptSynchronous: true
                ))
                let originX = params.leftInset + floorToScreenPixels((contentSize.width - params.leftInset - params.rightInset - textLayout.size.width) / 2.0)
                strongSelf.textNode.textNode.frame = CGRect(origin: CGPoint(x: originX, y: topInset), size: textLayout.size)
            })
        }
    }

    override func animateInsertion(_ currentTimestamp: Double, duration: Double, options: ListViewItemAnimationOptions) {
        self.layer.animateAlpha(from: 0.0, to: 1.0, duration: 0.4)
    }

    override func animateRemoved(_ currentTimestamp: Double, duration: Double) {
        self.layer.animateAlpha(from: 1.0, to: 0.0, duration: 0.15, removeOnCompletion: false)
    }
}
